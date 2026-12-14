#import <UIKit/UIKit.h>

@interface PlayerViewController : UIViewController

@property (nonatomic, copy) NSString *movieTitle;
@property (nonatomic, copy) NSString *groupTitle;
@property (nonatomic, strong) NSArray *episodes;
@property (nonatomic, assign) NSInteger currentIndex;

@end
