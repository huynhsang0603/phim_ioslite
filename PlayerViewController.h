#import <UIKit/UIKit.h>

@interface PlayerViewController : UIViewController

@property (nonatomic, copy) NSString *movieTitle;
@property (nonatomic, copy) NSString *curServerTitle;
@property (nonatomic, strong) NSArray *servers;
@property (nonatomic, assign) NSInteger currentServerIndex;
@property (nonatomic, assign) NSInteger currentIndex;

- (void)loadNewPayload:(NSDictionary *)dict;
- (void)expandFromPiP;

- (void)handleCloseTapped;

@end
