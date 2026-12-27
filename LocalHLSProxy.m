#import "LocalHLSProxy.h"
#import <sys/socket.h>
#import <netinet/in.h>
#import <arpa/inet.h>
#import <unistd.h>
#import <signal.h>
#import <stdatomic.h>
#import <CommonCrypto/CommonDigest.h>

@interface LocalHLSProxy () {
    int _listenSocket;
    uint16_t _port;
    BOOL _isRunning;
    atomic_int _seekGeneration;
}

@property (nonatomic, strong) NSURLSession *multiSession;
@property (nonatomic, strong) dispatch_queue_t serverQueue;
@property (nonatomic, strong) dispatch_queue_t clientQueue;
@property (nonatomic, strong) NSString *cacheDir;
@property (nonatomic, strong) NSMutableSet<NSString *> *downloadingFiles;
@property (nonatomic, strong) NSLock *downloadLock;

@end

@implementation LocalHLSProxy

+ (instancetype)sharedProxy {
    static LocalHLSProxy *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[LocalHLSProxy alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        signal(SIGPIPE, SIG_IGN);
        atomic_init(&_seekGeneration, 0);
        
        _serverQueue = dispatch_queue_create("com.vsmov.hlsproxy.server", DISPATCH_QUEUE_SERIAL);
        _clientQueue = dispatch_queue_create("com.vsmov.hlsproxy.client", DISPATCH_QUEUE_CONCURRENT);
        _downloadingFiles = [NSMutableSet set];
        _downloadLock = [[NSLock alloc] init];
        
        _cacheDir = [NSTemporaryDirectory() stringByAppendingPathComponent:@"hls_cache"];
        [[NSFileManager defaultManager] createDirectoryAtPath:_cacheDir withIntermediateDirectories:YES attributes:nil error:nil];
        
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        config.HTTPMaximumConnectionsPerHost = 4;
        config.timeoutIntervalForRequest = 8.0;
        config.timeoutIntervalForResource = 15.0;
        config.URLCache = nil;
        _multiSession = [NSURLSession sessionWithConfiguration:config];
        
        [self startServer];
    }
    return self;
}

- (void)dealloc {
    [self stopProxy];
}

#pragma mark - Socket Server Lifecycle

- (BOOL)startServer {
    if (_isRunning && _listenSocket > 0) return YES;
    
    _listenSocket = socket(AF_INET, SOCK_STREAM, 0);
    if (_listenSocket < 0) return NO;
    
    int yes = 1;
    setsockopt(_listenSocket, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes));
    setsockopt(_listenSocket, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes));
    
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    addr.sin_port = 0;
    
    if (bind(_listenSocket, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        close(_listenSocket);
        _listenSocket = -1;
        return NO;
    }
    
    socklen_t len = sizeof(addr);
    if (getsockname(_listenSocket, (struct sockaddr *)&addr, &len) == 0) {
        _port = ntohs(addr.sin_port);
    }
    
    if (listen(_listenSocket, 16) < 0) {
        close(_listenSocket);
        _listenSocket = -1;
        return NO;
    }
    
    _isRunning = YES;
    __weak typeof(self) weakSelf = self;
    dispatch_async(_serverQueue, ^{
        [weakSelf acceptLoop];
    });
    
    return YES;
}

- (void)acceptLoop {
    while (_isRunning && _listenSocket >= 0) {
        struct sockaddr_in clientAddr;
        socklen_t clientLen = sizeof(clientAddr);
        int clientSocket = accept(_listenSocket, (struct sockaddr *)&clientAddr, &clientLen);
                if (clientSocket < 0) {
            if (!_isRunning) break;
            _isRunning = NO;
            close(_listenSocket);
            _listenSocket = -1;
            break;
        }

        
        int yes = 1;
        setsockopt(clientSocket, SOL_SOCKET, SO_NOSIGPIPE, &yes, sizeof(yes));
        
        __weak typeof(self) weakSelf = self;
        dispatch_async(_clientQueue, ^{
            @autoreleasepool {
                [weakSelf handleClientSocket:clientSocket];
            }
        });
    }
}

- (void)stopProxy {

- (void)restartServer;

    _isRunning = NO;
    if (_listenSocket >= 0) {
        close(_listenSocket);
        _listenSocket = -1;
    }
    [self resetCacheForSeek];
}
- (void)restartServer {
    [self stopProxy];
    [self startServer];
}

#pragma mark - Public API & Cache Cleanup

- (NSURL *)proxiedURLFromOriginalM3U8:(NSString *)m3u8URL referer:(NSString *)referer {
    if (!m3u8URL || m3u8URL.length == 0) return nil;
    if (!_isRunning || _port == 0) {
        if (![self startServer]) return [NSURL URLWithString:m3u8URL];
    }
    
    [self resetCacheForSeek];
    
    NSString *encodedURL = [self base64Encode:m3u8URL];
    NSString *encodedRef = [self base64Encode:(referer ?: @"")];
    NSString *localStr = [NSString stringWithFormat:@"http://127.0.0.1:%hu/manifest.m3u8?u=%@&r=%@", _port, encodedURL, encodedRef];
    return [NSURL URLWithString:localStr];
}

- (void)rebuildHttpSession {
    [self.multiSession invalidateAndCancel];
    NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
    cfg.HTTPMaximumConnectionsPerHost = 4;
    cfg.timeoutIntervalForRequest = 8.0;
    cfg.timeoutIntervalForResource = 15.0;
    cfg.URLCache = nil;
    self.multiSession = [NSURLSession sessionWithConfiguration:cfg];
}

- (void)resetCacheForSeek {
    atomic_fetch_add(&_seekGeneration, 1);
    [self rebuildHttpSession];
    [self.downloadLock lock];
    [self.downloadingFiles removeAllObjects];
    [self.downloadLock unlock];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSArray *files = [fm contentsOfDirectoryAtPath:self.cacheDir error:nil];
    for (NSString *file in files) {
        [fm removeItemAtPath:[self.cacheDir stringByAppendingPathComponent:file] error:nil];
    }
}

#pragma mark - HTTP Request Handling


- (void)handleClientSocket:(int)sock {
    char buffer[4096];
    ssize_t bytesRead = recv(sock, buffer, sizeof(buffer) - 1, 0);
    if (bytesRead <= 0) {
        close(sock);
        return;
    }
    buffer[bytesRead] = '\0';
    
    NSString *requestStr = [NSString stringWithUTF8String:buffer];
    NSArray<NSString *> *lines = [requestStr componentsSeparatedByString:@"\r\n"];
    if (lines.count == 0) {
        close(sock);
        return;
    }
    
    NSArray<NSString *> *firstLineParts = [lines[0] componentsSeparatedByString:@" "];
    if (firstLineParts.count < 2) {
        close(sock);
        return;
    }
    
    NSString *pathWithQuery = firstLineParts[1];
    NSURLComponents *comps = [NSURLComponents componentsWithString:pathWithQuery];
    NSString *path = comps.path ?: @"";
    
    NSString *encodedU = nil;
    NSString *encodedR = nil;
    for (NSURLQueryItem *item in comps.queryItems) {
        if ([item.name isEqualToString:@"u"]) encodedU = item.value;
        else if ([item.name isEqualToString:@"r"]) encodedR = item.value;
    }
    
    NSString *targetURL = [self base64Decode:encodedU];
    NSString *referer = [self base64Decode:encodedR];
    
    if (!targetURL || targetURL.length == 0) {
        [self sendError:400 toSocket:sock];
        close(sock);
        return;
    }
    
    if ([path hasSuffix:@".m3u8"]) {
        [self serveM3U8:targetURL referer:referer toSocket:sock];
    } else {
        [self serveSegment:targetURL referer:referer toSocket:sock];
    }
    
    close(sock);
}
- (void)serveM3U8:(NSString *)m3u8URL referer:(NSString *)referer toSocket:(int)sock {
    NSData *rawData = [self syncFetchData:m3u8URL referer:referer];
    if (!rawData || rawData.length == 0) {
        [self sendError:502 toSocket:sock];
        return;
    }
    
    NSString *content = [[NSString alloc] initWithData:rawData encoding:NSUTF8StringEncoding];
    if (!content) {
        [self sendError:500 toSocket:sock];
        return;
    }
    
    NSURL *baseURL = [NSURL URLWithString:m3u8URL];
    NSMutableString *rewritten = [NSMutableString string];
    NSArray<NSString *> *lines = [content componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    
    NSString *encodedRef = [self base64Encode:(referer ?: @"")];
    
    for (NSString *line in lines) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (trimmed.length == 0) continue;
        
        if ([trimmed hasPrefix:@"#"]) {
            NSString *modifiedTag = [self rewriteTagURI:trimmed baseURL:baseURL encodedReferer:encodedRef];
            [rewritten appendFormat:@"%@\n", modifiedTag];
        } else {
            NSURL *resolvedURL = [NSURL URLWithString:trimmed relativeToURL:baseURL];
            NSString *absStr = resolvedURL.absoluteString ?: trimmed;
            NSString *encodedSeg = [self base64Encode:absStr];
            
            BOOL isSubPlaylist = ([absStr.lowercaseString containsString:@".m3u8"]);
            NSString *endpoint = isSubPlaylist ? @"playlist.m3u8" : @"segment.ts";
            [rewritten appendFormat:@"http://127.0.0.1:%hu/%@?u=%@&r=%@\n", _port, endpoint, encodedSeg, encodedRef];
        }
    }
    
    NSData *outData = [rewritten dataUsingEncoding:NSUTF8StringEncoding];
    NSString *header = [NSString stringWithFormat:
                        @"HTTP/1.1 200 OK\r\n"
                        @"Content-Type: application/vnd.apple.mpegurl\r\n"
                        @"Content-Length: %lu\r\n"
                        @"Connection: close\r\n\r\n", (unsigned long)outData.length];
    
    [self writeAllBytes:header.UTF8String length:strlen(header.UTF8String) toSocket:sock];
    [self writeAllBytes:outData.bytes length:outData.length toSocket:sock];
}

- (NSString *)rewriteTagURI:(NSString *)tagLine baseURL:(NSURL *)baseURL encodedReferer:(NSString *)encodedRef {
    NSRange uriRange = [tagLine rangeOfString:@"URI=\""];
    if (uriRange.location == NSNotFound) return tagLine;
    
    NSUInteger start = NSMaxRange(uriRange);
    NSRange endRange = [tagLine rangeOfString:@"\"" options:0 range:NSMakeRange(start, tagLine.length - start)];
    if (endRange.location == NSNotFound) return tagLine;
    
    NSString *rawURI = [tagLine substringWithRange:NSMakeRange(start, endRange.location - start)];
    NSURL *resolved = [NSURL URLWithString:rawURI relativeToURL:baseURL];
    NSString *absStr = resolved.absoluteString ?: rawURI;
    NSString *encodedU = [self base64Encode:absStr];
    NSString *proxied = [NSString stringWithFormat:@"http://127.0.0.1:%hu/key.bin?u=%@&r=%@", _port, encodedU, encodedRef];
    
    return [tagLine stringByReplacingCharactersInRange:NSMakeRange(start, endRange.location - start) withString:proxied];
}

- (void)serveSegment:(NSString *)segURL referer:(NSString *)referer toSocket:(int)sock {
    NSInteger startGen = atomic_load(&_seekGeneration);
    NSString *filePath = [self tempFilePathForURL:segURL];
    NSFileManager *fm = [NSFileManager defaultManager];
    
    int waitCount = 0;
    while ([self isFileDownloading:filePath] && waitCount < 80) {
        if (startGen != atomic_load(&_seekGeneration)) return;
        usleep(100000);
        waitCount++;
    }
    
       if (![fm fileExistsAtPath:filePath]) {
        [self markFile:filePath downloading:YES];
        BOOL ok = [self syncDownloadUrl:segURL toPath:filePath referer:referer];
        if (!ok && startGen == atomic_load(&_seekGeneration)) {
            usleep(200000);
            ok = [self syncDownloadUrl:segURL toPath:filePath referer:referer];
        }
        [self markFile:filePath downloading:NO];
        
        if (!ok || ![fm fileExistsAtPath:filePath]) {
            [self sendError:502 toSocket:sock];
            return;
        }
    }

    
    if (startGen != atomic_load(&_seekGeneration)) return;
    
    [self prefetchNextByPattern:segURL count:1 referer:referer];
    
    NSDictionary *attrs = [fm attributesOfItemAtPath:filePath error:nil];
    unsigned long long fileSize = [attrs fileSize];
    if (fileSize == 0) {
        [self sendError:502 toSocket:sock];
        return;
    }
    
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingAtPath:filePath];
    if (!handle) {
        [self sendError:500 toSocket:sock];
        return;
    }
    
    NSString *header = [NSString stringWithFormat:
                        @"HTTP/1.1 200 OK\r\n"
                        @"Content-Type: video/MP2T\r\n"
                        
                        @"Content-Length: %llu\r\n"
                        @"Connection: close\r\n\r\n", fileSize];
    
    if (![self writeAllBytes:header.UTF8String length:strlen(header.UTF8String) toSocket:sock]) {
        [handle closeFile];
        return;
    }
    
    while (YES) {
        if (startGen != atomic_load(&_seekGeneration)) break;
        @autoreleasepool {
            NSData *chunk = [handle readDataOfLength:32768];
            if (chunk.length == 0) break;
            if (![self writeAllBytes:chunk.bytes length:chunk.length toSocket:sock]) {
                break;
            }
        }
    }
        
        [handle closeFile];
    if (fileSize > 10240) {
        [fm removeItemAtPath:filePath error:nil];
    }
}

#pragma mark - Prefetch & Sync Download (Disk-Direct)

    
#pragma mark - Prefetch & Sync Download (Disk-Direct)

- (void)prefetchNextByPattern:(NSString *)currentURL count:(NSInteger)count referer:(NSString *)referer {
    NSInteger currentGen = atomic_load(&_seekGeneration);
    if (!currentURL || count <= 0) return;
    
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:@"(\\d+)(\\.[a-zA-Z0-9]+)(\\?.*)?$" options:0 error:nil];
    NSTextCheckingResult *match = [regex firstMatchInString:currentURL options:0 range:NSMakeRange(0, currentURL.length)];
    
    if (!match || match.numberOfRanges < 3) return;
    
    NSRange numRange = [match rangeAtIndex:1];
    NSString *numStr = [currentURL substringWithRange:numRange];
    NSInteger currentNum = [numStr integerValue];
    NSUInteger padLength = numStr.length;
    
    NSMutableArray<NSString *> *nextURLs = [NSMutableArray array];
    for (NSInteger i = 1; i <= count; i++) {
        NSString *format = [NSString stringWithFormat:@"%%0%luld", (unsigned long)padLength];
        NSString *nextNumStr = [NSString stringWithFormat:format, (long)(currentNum + i)];
        NSString *nextURL = [currentURL stringByReplacingCharactersInRange:numRange withString:nextNumStr];
        [nextURLs addObject:nextURL];
    }
    
    [self prefetchSegments:nextURLs referer:referer generation:currentGen];
}

- (void)prefetchSegments:(NSArray<NSString *> *)urls referer:(NSString *)referer generation:(NSInteger)gen {
    if (urls.count == 0 || gen != atomic_load(&_seekGeneration)) return;
    
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        for (NSString *urlStr in urls) {
            if (gen != atomic_load(&_seekGeneration)) break;
            
            NSString *destPath = [self tempFilePathForURL:urlStr];
            if ([[NSFileManager defaultManager] fileExistsAtPath:destPath] || [self isFileDownloading:destPath]) {
                continue;
            }
            
            @autoreleasepool {
                [self markFile:destPath downloading:YES];
                [self syncDownloadUrl:urlStr toPath:destPath referer:referer];
                [self markFile:destPath downloading:NO];
            }
        }
    });
}

- (NSMutableURLRequest *)buildCDNRequestWithURL:(NSURL *)url referer:(NSString *)referer timeout:(NSTimeInterval)timeout {
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:url
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:timeout];
    [req setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 10_3_3 like Mac OS X) AppleWebKit/603.3.8 (KHTML, like Gecko) Mobile/14G60" forHTTPHeaderField:@"User-Agent"];
    [req setValue:@"*/*" forHTTPHeaderField:@"Accept"];
    [req setValue:@"vi-VN,vi;q=0.9,en-US;q=0.8,en;q=0.7" forHTTPHeaderField:@"Accept-Language"];
    [req setValue:@"keep-alive" forHTTPHeaderField:@"Connection"];
    
    NSString *cleanOrigin = @"https://vsmov.com";
    if (referer.length > 0) {
        NSString *trimmedRef = [referer stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        NSURL *refURL = [NSURL URLWithString:trimmedRef];
        if (refURL.scheme.length > 0 && refURL.host.length > 0) {
            cleanOrigin = [NSString stringWithFormat:@"%@://%@", refURL.scheme, refURL.host];
        } else if (trimmedRef.length > 0) {
            cleanOrigin = [trimmedRef hasSuffix:@"/"] ? [trimmedRef substringToIndex:trimmedRef.length - 1] : trimmedRef;
        }
    }
    
    [req setValue:cleanOrigin forHTTPHeaderField:@"Origin"];
    [req setValue:[cleanOrigin stringByAppendingString:@"/"] forHTTPHeaderField:@"Referer"];
    
    return req;
}

- (NSData *)syncFetchData:(NSString *)urlStr referer:(NSString *)referer {
    NSInteger startGen = atomic_load(&_seekGeneration);
    if (!urlStr) return nil;
    
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) return nil;
    
    NSMutableURLRequest *req = [self buildCDNRequestWithURL:url referer:referer timeout:12.0];
    
    __block NSData *resultData = nil;
    dispatch_semaphore_t sema = dispatch_semaphore_create(0);
    
    NSURLSessionDataTask *task = [self.multiSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        if (!error && data && startGen == atomic_load(&_seekGeneration)) {
            NSHTTPURLResponse *httpResp = (NSHTTPURLResponse *)response;
            if (!httpResp || (httpResp.statusCode >= 200 && httpResp.statusCode < 300)) {
                resultData = data;
            }
        }
        dispatch_semaphore_signal(sema);
    }];
    
    [task resume];
    
    while (dispatch_semaphore_wait(sema, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC))) != 0) {
        if (startGen != atomic_load(&_seekGeneration)) {
            [task cancel];
            break;
        }
    }
    
    return resultData;
}

- (BOOL)syncDownloadUrl:(NSString *)urlStr toPath:(NSString *)destPath referer:(NSString *)referer {
    NSInteger startGen = atomic_load(&_seekGeneration);
    if (!urlStr || !destPath) return NO;
    
    NSURL *url = [NSURL URLWithString:urlStr];
    if (!url) return NO;
    
    NSMutableURLRequest *req = [self buildCDNRequestWithURL:url referer:referer timeout:10.0];
    
    __block BOOL success = NO;
    dispatch_semaphore_t sema = dispatch_semaphore_create(0);
    
    NSURLSessionDownloadTask *task = [self.multiSession downloadTaskWithRequest:req completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
        @autoreleasepool {
            if (!error && location && startGen == atomic_load(&_seekGeneration)) {
                NSHTTPURLResponse *httpResp = (NSHTTPURLResponse *)response;
                if (!httpResp || (httpResp.statusCode >= 200 && httpResp.statusCode < 300)) {
                    NSData *raw = [NSData dataWithContentsOfURL:location];
                    if (raw.length > 0) {
                        const uint8_t *b = (const uint8_t *)raw.bytes;
                        NSUInteger off = 0;
                        if (raw.length >= 376 && b[0] != 0x47) {
                            NSUInteger limit = MIN(raw.length - 188, 4096);
                            for (NSUInteger i = 1; i < limit; i++) {
                                if (b[i] == 0x47 && b[i + 188] == 0x47) {
                                    off = i;
                                    break;
                                }
                            }
                        }
                        NSData *clean = (off > 0) ? [raw subdataWithRange:NSMakeRange(off, raw.length - off)] : raw;
                        [[NSFileManager defaultManager] removeItemAtPath:destPath error:nil];
                        if ([clean writeToFile:destPath atomically:YES]) {
                            success = YES;
                        }
                    }
                }
            }
        }
        dispatch_semaphore_signal(sema);
    }];
    
    [task resume];
    
    while (dispatch_semaphore_wait(sema, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC))) != 0) {
        if (startGen != atomic_load(&_seekGeneration)) {
            [task cancel];
            break;
        }
    }
    
    return success;
}


#pragma mark - Helpers

- (BOOL)writeAllBytes:(const void *)bytes length:(size_t)length toSocket:(int)sock {
    const uint8_t *ptr = (const uint8_t *)bytes;
    size_t remaining = length;
    while (remaining > 0) {
        ssize_t sent = send(sock, ptr, remaining, 0);
        if (sent <= 0) return NO;
        ptr += sent;
        remaining -= sent;
    }
    return YES;
}

- (void)sendError:(int)code toSocket:(int)sock {
    NSString *resp = [NSString stringWithFormat:@"HTTP/1.1 %d Error\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", code];
    [self writeAllBytes:resp.UTF8String length:strlen(resp.UTF8String) toSocket:sock];
}

- (BOOL)isFileDownloading:(NSString *)path {
    [self.downloadLock lock];
    BOOL exists = [self.downloadingFiles containsObject:path];
    [self.downloadLock unlock];
    return exists;
}

- (void)markFile:(NSString *)path downloading:(BOOL)downloading {
    [self.downloadLock lock];
    if (downloading) {
        [self.downloadingFiles addObject:path];
    } else {
        [self.downloadingFiles removeObject:path];
    }
    [self.downloadLock unlock];
}

- (NSString *)tempFilePathForURL:(NSString *)urlStr {
    const char *cStr = urlStr.UTF8String;
    unsigned char digest[CC_MD5_DIGEST_LENGTH];
    CC_MD5(cStr, (CC_LONG)strlen(cStr), digest);
    NSMutableString *hash = [NSMutableString stringWithCapacity:CC_MD5_DIGEST_LENGTH * 2];
    for (int i = 0; i < CC_MD5_DIGEST_LENGTH; i++) {
        [hash appendFormat:@"%02x", digest[i]];
    }
    return [self.cacheDir stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.ts", hash]];
}

- (NSString *)base64Encode:(NSString *)str {
    NSData *data = [str dataUsingEncoding:NSUTF8StringEncoding];
    NSString *b64 = [data base64EncodedStringWithOptions:0];
    b64 = [b64 stringByReplacingOccurrencesOfString:@"+" withString:@"-"];
    b64 = [b64 stringByReplacingOccurrencesOfString:@"/" withString:@"_"];
    b64 = [b64 stringByReplacingOccurrencesOfString:@"=" withString:@""];
    return b64;
}

- (NSString *)base64Decode:(NSString *)b64 {
    if (!b64 || b64.length == 0) return nil;
    NSString *s = [b64 stringByReplacingOccurrencesOfString:@"-" withString:@"+"];
    s = [s stringByReplacingOccurrencesOfString:@"_" withString:@"/"];
    while (s.length % 4 != 0) {
        s = [s stringByAppendingString:@"="];
    }
    NSData *data = [[NSData alloc] initWithBase64EncodedString:s options:0];
    if (!data) return nil;
    return [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
}

@end

