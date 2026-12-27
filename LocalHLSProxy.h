#import <Foundation/Foundation.h>

@interface LocalHLSProxy : NSObject

+ (instancetype)sharedProxy;
- (NSURL *)proxiedURLFromOriginalM3U8:(NSString *)m3u8URL referer:(NSString *)referer;
- (void)resetCacheForSeek;
- (void)stopProxy;
- (void)stopProxy;
- (void)restartServer;

@end
