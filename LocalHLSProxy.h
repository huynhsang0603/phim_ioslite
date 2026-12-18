#import <Foundation/Foundation.h>

@interface LocalHLSProxy : NSObject

+ (instancetype)sharedProxy;
- (void)startServer;
- (void)stopServer;
- (NSURL *)proxiedURLFromOriginalM3U8:(NSString *)m3u8Url referer:(NSString *)referer;

@end
