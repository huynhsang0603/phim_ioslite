
//Phần 1: Khai báo & Khởi tạo Server nội bộ

#import "LocalHLSProxy.h"
#import <sys/socket.h>
#import <netinet/in.h>
#import <arpa/inet.h>

@interface LocalHLSProxy ()
@property (nonatomic, assign) int listenSocket;
@property (nonatomic, assign) uint16_t port;
@property (nonatomic, assign) BOOL isRunning;
@property (nonatomic, strong) NSURLSession *multiSession;
@property (nonatomic, strong) NSCache *segmentCache;
@property (nonatomic, strong) NSMutableSet *inFlightUrls;
@property (nonatomic, strong) dispatch_queue_t serverQueue;

- (void)handleClientSocket:(int)clientSock;
- (void)serveM3U8:(NSString *)m3u8Url referer:(NSString *)referer toSocket:(int)sock;
- (void)serveSegment:(NSString *)segUrl referer:(NSString *)referer toSocket:(int)sock;
- (void)prefetchNextByPattern:(NSString *)currentUrl count:(NSInteger)count referer:(NSString *)referer;
- (void)prefetchSegments:(NSArray<NSString *> *)urls referer:(NSString *)referer;
- (NSData *)syncFetchData:(NSString *)urlStr referer:(NSString *)referer;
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
        _port = 18989;
        _serverQueue = dispatch_queue_create("com.phimlite.localproxy", DISPATCH_QUEUE_CONCURRENT);
        _inFlightUrls = [NSMutableSet set];
        
        _segmentCache = [[NSCache alloc] init];
        _segmentCache.totalCostLimit = 12 * 1024 * 1024;
        _segmentCache.countLimit = 8;
        
        NSURLSessionConfiguration *config = [NSURLSessionConfiguration defaultSessionConfiguration];
        config.HTTPMaximumConnectionsPerHost = 4;
        config.timeoutIntervalForRequest = 15.0;
        config.requestCachePolicy = NSURLRequestReloadIgnoringLocalCacheData;
        _multiSession = [NSURLSession sessionWithConfiguration:config];
    }
    return self;
}

- (void)startServer {
    if (self.isRunning) return;
    
    self.listenSocket = socket(AF_INET, SOCK_STREAM, 0);
    if (self.listenSocket < 0) return;
    
    int reuse = 1;
    setsockopt(self.listenSocket, SOL_SOCKET, SO_REUSEADDR, &reuse, sizeof(reuse));
    
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_addr.s_addr = inet_addr("127.0.0.1");
    addr.sin_port = htons(self.port);
    
    if (bind(self.listenSocket, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
        close(self.listenSocket);
        return;
    }
    
    if (listen(self.listenSocket, 16) < 0) {
        close(self.listenSocket);
        return;
    }
    
    self.isRunning = YES;
    dispatch_async(self.serverQueue, ^{
        while (self.isRunning) {
            struct sockaddr_in clientAddr;
            socklen_t clientLen = sizeof(clientAddr);
            int clientSock = accept(self.listenSocket, (struct sockaddr *)&clientAddr, &clientLen);
            if (clientSock >= 0) {
                dispatch_async(self.serverQueue, ^{
                    [self handleClientSocket:clientSock];
                });
            }
        }
    });
}

- (void)stopServer {
    self.isRunning = NO;
    if (self.listenSocket >= 0) {
        close(self.listenSocket);
        self.listenSocket = -1;
    }
    [self.segmentCache removeAllObjects];
}

- (NSURL *)proxiedURLFromOriginalM3U8:(NSString *)m3u8Url referer:(NSString *)referer {
    if (!self.isRunning) [self startServer];
    NSString *encUrl = [m3u8Url stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *encRef = [referer stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    NSString *localStr = [NSString stringWithFormat:@"http://127.0.0.1:%d/m3u8?u=%@&r=%@", self.port, encUrl, encRef ?: @""];
    return [NSURL URLWithString:localStr];
}
//Phần 2: Phân luồng yêu cầu & Viết lại danh sách phát 
- (void)handleClientSocket:(int)clientSock {
    char buffer[4096];
    ssize_t bytesRead = recv(clientSock, buffer, sizeof(buffer) - 1, 0);
    if (bytesRead <= 0) {
        close(clientSock);
        return;
    }
    buffer[bytesRead] = '\0';
    
    NSString *reqStr = [NSString stringWithUTF8String:buffer];
    NSArray *lines = [reqStr componentsSeparatedByString:@"\r\n"];
    if (lines.count == 0) { close(clientSock); return; }
    
    NSArray *reqParts = [lines[0] componentsSeparatedByString:@" "];
    if (reqParts.count < 2) { close(clientSock); return; }
    
    NSString *pathAndQuery = reqParts[1];
    NSURLComponents *comps = [NSURLComponents componentsWithString:pathAndQuery];
    NSString *targetUrl = nil;
    NSString *referer = @"https://vsmov.com";
    
    for (NSURLQueryItem *item in comps.queryItems) {
        if ([item.name isEqualToString:@"u"]) targetUrl = item.value;
        if ([item.name isEqualToString:@"r"] && item.value.length > 0) referer = item.value;
    }
    
    if (!targetUrl) {
        close(clientSock);
        return;
    }
    
    if ([comps.path isEqualToString:@"/m3u8"]) {
        [self serveM3U8:targetUrl referer:referer toSocket:clientSock];
    } else if ([comps.path isEqualToString:@"/seg"]) {
        [self serveSegment:targetUrl referer:referer toSocket:clientSock];
    } else {
        close(clientSock);
    }
}

- (void)serveM3U8:(NSString *)m3u8Url referer:(NSString *)referer toSocket:(int)sock {
    NSData *data = [self syncFetchData:m3u8Url referer:referer];
    if (!data) {
        const char *err = "HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n";
        send(sock, err, strlen(err), 0);
        close(sock);
        return;
    }
    
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    NSString *baseUrl = [m3u8Url stringByDeletingLastPathComponent];
    if (![baseUrl hasSuffix:@"/"]) baseUrl = [baseUrl stringByAppendingString:@"/"];
    
    NSURL *parsedM3u8 = [NSURL URLWithString:m3u8Url];
    NSString *originUrl = [NSString stringWithFormat:@"%@://%@", parsedM3u8.scheme, parsedM3u8.host];
    
    NSMutableArray *outLines = [NSMutableArray array];
    NSMutableArray *segmentUrls = [NSMutableArray array];
    NSString *encRef = [referer stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
    
    for (NSString *rawLine in [text componentsSeparatedByString:@"\n"]) {
        NSString *line = [rawLine stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (line.length == 0 || [line hasPrefix:@"#"]) {
            [outLines addObject:rawLine];
            continue;
        }
        
        NSString *absUrl = line;
        if (![line hasPrefix:@"http"]) {
            absUrl = [line hasPrefix:@"/"] ? [originUrl stringByAppendingString:line] : [baseUrl stringByAppendingString:line];
        }
        
        NSString *encSeg = [absUrl stringByAddingPercentEncodingWithAllowedCharacters:[NSCharacterSet URLQueryAllowedCharacterSet]];
        if ([absUrl rangeOfString:@".m3u8"].location != NSNotFound) {
            [outLines addObject:[NSString stringWithFormat:@"http://127.0.0.1:%d/m3u8?u=%@&r=%@", self.port, encSeg, encRef]];
        } else {
            [segmentUrls addObject:absUrl];
            [outLines addObject:[NSString stringWithFormat:@"http://127.0.0.1:%d/seg?u=%@&r=%@", self.port, encSeg, encRef]];
        }
    }
    
    if (segmentUrls.count > 0) {
        NSRange range = NSMakeRange(0, MIN(4, segmentUrls.count));
        [self prefetchSegments:[segmentUrls subarrayWithRange:range] referer:referer];
    }
    
    NSData *outData = [[outLines componentsJoinedByString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
    NSString *header = [NSString stringWithFormat:@"HTTP/1.1 200 OK\r\nContent-Type: application/vnd.apple.mpegurl\r\nContent-Length: %lu\r\nConnection: close\r\n\r\n", (unsigned long)outData.length];
    
    send(sock, header.UTF8String, header.length, 0);
    send(sock, outData.bytes, outData.length, 0);
    close(sock);
}

- (void)serveSegment:(NSString *)segUrl referer:(NSString *)referer toSocket:(int)sock {
    [self prefetchNextByPattern:segUrl count:4 referer:referer];
    
    NSData *segData = [self.segmentCache objectForKey:segUrl];
    if (!segData) {
        segData = [self syncFetchData:segUrl referer:referer];
        if (segData) {
            [self.segmentCache setObject:segData forKey:segUrl cost:segData.length];
        }
    }
    
    if (!segData) {
        const char *err = "HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n";
        send(sock, err, strlen(err), 0);
        close(sock);
        return;
    }
    
    NSString *header = [NSString stringWithFormat:@"HTTP/1.1 200 OK\r\nContent-Type: video/mp2t\r\nContent-Length: %lu\r\nAccept-Ranges: bytes\r\nConnection: close\r\n\r\n", (unsigned long)segData.length];
    send(sock, header.UTF8String, header.length, 0);
    send(sock, segData.bytes, segData.length, 0);
    close(sock);
}

- (void)prefetchNextByPattern:(NSString *)currentUrl count:(NSInteger)count referer:(NSString *)referer {
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:@"(\\d+)(\\.(ts|png|jpg).*)$" options:NSRegularExpressionCaseInsensitive error:nil];
    NSTextCheckingResult *match = [regex firstMatchInString:currentUrl options:0 range:NSMakeRange(0, currentUrl.length)];
    if (!match) return;
    
    NSString *numStr = [currentUrl substringWithRange:[match rangeAtIndex:1]];
    NSString *suffix = [currentUrl substringWithRange:[match rangeAtIndex:2]];
    NSString *prefix = [currentUrl substringToIndex:[match rangeAtIndex:1].location];
    NSInteger currentNum = [numStr integerValue];
    
    NSMutableArray *nextUrls = [NSMutableArray array];
    NSString *fmt = [NSString stringWithFormat:@"%%0%luld", (unsigned long)numStr.length];
    for (NSInteger i = 1; i <= count; i++) {
        NSString *nextNumStr = [NSString stringWithFormat:fmt, (long)(currentNum + i)];
        [nextUrls addObject:[NSString stringWithFormat:@"%@%@%@", prefix, nextNumStr, suffix]];
    }
    [self prefetchSegments:nextUrls referer:referer];
}



//Phần 3: Tải đa luồng 4 kết nối & Đẩy vào RAM Cache
- (void)prefetchSegments:(NSArray<NSString *> *)urls referer:(NSString *)referer {
    NSString *cleanOrigin = [referer hasSuffix:@"/"] ? [referer substringToIndex:referer.length - 1] : referer;
    NSString *fullReferer = [referer hasSuffix:@"/"] ? referer : [referer stringByAppendingString:@"/"];

    for (NSString *u in urls) {
        if ([self.segmentCache objectForKey:u]) continue;
        @synchronized (self.inFlightUrls) {
            if ([self.inFlightUrls containsObject:u]) continue;
            [self.inFlightUrls addObject:u];
        }
        
        NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:u]];
        [req setValue:cleanOrigin forHTTPHeaderField:@"Origin"];
        [req setValue:fullReferer forHTTPHeaderField:@"Referer"];
        [req setValue:@"*/*" forHTTPHeaderField:@"Accept"];
        [req setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 10_3_3 like Mac OS X) AppleWebKit/603.3.8" forHTTPHeaderField:@"User-Agent"];
        
        [[self.multiSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            NSHTTPURLResponse *httpRes = (NSHTTPURLResponse *)response;
            if (data && httpRes.statusCode == 200) {
                [self.segmentCache setObject:data forKey:u cost:data.length];
            }
            @synchronized (self.inFlightUrls) {
                [self.inFlightUrls removeObject:u];
            }
        }] resume];
    }
}

- (NSData *)syncFetchData:(NSString *)urlStr referer:(NSString *)referer {
    dispatch_semaphore_t sema = dispatch_semaphore_create(0);
    __block NSData *result = nil;
    
    NSString *cleanOrigin = [referer hasSuffix:@"/"] ? [referer substringToIndex:referer.length - 1] : referer;
    NSString *fullReferer = [referer hasSuffix:@"/"] ? referer : [referer stringByAppendingString:@"/"];
    
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:urlStr]];
    [req setValue:cleanOrigin forHTTPHeaderField:@"Origin"];
    [req setValue:fullReferer forHTTPHeaderField:@"Referer"];
    [req setValue:@"*/*" forHTTPHeaderField:@"Accept"];
    [req setValue:@"Mozilla/5.0 (iPhone; CPU iPhone OS 10_3_3 like Mac OS X) AppleWebKit/603.3.8" forHTTPHeaderField:@"User-Agent"];
    
    [[self.multiSession dataTaskWithRequest:req completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSHTTPURLResponse *httpRes = (NSHTTPURLResponse *)response;
        if (data && httpRes.statusCode == 200) {
            result = data;
        }
        dispatch_semaphore_signal(sema);
    }] resume];
    
    dispatch_semaphore_wait(sema, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(15 * NSEC_PER_SEC)));
    return result;
}

@end
