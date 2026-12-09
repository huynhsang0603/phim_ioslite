#import "AppDelegate.h"

@interface AppDelegate () <UIWebViewDelegate>
@property (strong, nonatomic) UIWebView *webView;
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    NSDictionary *userAgentDict = @{
        @"UserAgent": @"Mozilla/5.0 (iPad; CPU OS 10_3_3 like Mac OS X) AppleWebKit/603.3.8 (KHTML, like Gecko) Version/10.0 Mobile/14G60 Safari/602.1"
    };
    [[NSUserDefaults standardUserDefaults] registerDefaults:userAgentDict];

    // Khởi tạo Window không tham số để iOS tự cấp đúng 100% kích thước màn hình thật (tránh gọi bounds qua objc_msgSend_stret)
    self.window = [[UIWindow alloc] init];
    self.window.backgroundColor = [UIColor blackColor];

    UIViewController *vc = [[UIViewController alloc] init];
    vc.view.backgroundColor = [UIColor blackColor];
    self.window.rootViewController = vc;
    [self.window makeKeyAndVisible];

    // Lấy chiều rộng và cao thông qua layer.bounds.size (an toàn trên armv7) hoặc đặt chiều cao thanh trạng thái chuẩn 20pt
    CGFloat statusBarHeight = 20.0;
    CGSize viewSize = vc.view.layer.bounds.size;
    CGRect webFrame = CGRectMake(0, statusBarHeight, viewSize.width, viewSize.height - statusBarHeight);

    self.webView = [[UIWebView alloc] initWithFrame:webFrame];
    self.webView.delegate = self;
    self.webView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.webView.scalesPageToFit = NO;
    self.webView.allowsInlineMediaPlayback = YES;
    self.webView.mediaPlaybackRequiresUserAction = NO;
    self.webView.backgroundColor = [UIColor blackColor];
    self.webView.opaque = NO;

    UISwipeGestureRecognizer *swipeRight = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(handleSwipeRight:)];
    swipeRight.direction = UISwipeGestureRecognizerDirectionRight;
    [self.webView addGestureRecognizer:swipeRight];

    UITapGestureRecognizer *threeFingerTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleReload:)];
    threeFingerTap.numberOfTouchesRequired = 3;
    [self.webView addGestureRecognizer:threeFingerTap];

    NSString *fullURL = [@"https://lingering-hat-1d8f.huynhluan0603." stringByAppendingString:@"workers.dev/"];
    NSURL *url = [NSURL URLWithString:fullURL];
    NSURLRequest *request = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20.0];
    [self.webView loadRequest:request];

    [vc.view addSubview:self.webView];

    return YES;
}

- (void)handleSwipeRight:(UISwipeGestureRecognizer *)gesture {
    if ([self.webView canGoBack]) {
        [self.webView goBack];
    }
}

- (void)handleReload:(UITapGestureRecognizer *)gesture {
    [self.webView reload];
}

@end
