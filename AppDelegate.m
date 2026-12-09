#import "AppDelegate.h"

@interface AppDelegate () <UIWebViewDelegate>
@property (strong, nonatomic) UIWebView *webView;
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    // 1. Giả lập User-Agent chuẩn Safari iPad iOS 10 để load mượt M3U8 & Embed
    NSDictionary *userAgentDict = @{
        @"UserAgent": @"Mozilla/5.0 (iPad; CPU OS 10_3_3 like Mac OS X) AppleWebKit/603.3.8 (KHTML, like Gecko) Version/10.0 Mobile/14G60 Safari/602.1"
    };
    [[NSUserDefaults standardUserDefaults] registerDefaults:userAgentDict];

    // 2. Thiết lập khung màn hình chuẩn cho iPad (768x1024) hoặc iPhone (320x568)
    // Tránh gọi UIScreen.bounds trực tiếp để không phát sinh lỗi _objc_msgSend_stret trên 32-bit
    CGRect initialBounds = CGRectMake(0, 0, 768, 1024);
    if (UI_USER_INTERFACE_IDIOM() == UIUserInterfaceIdiomPhone) {
        initialBounds = CGRectMake(0, 0, 320, 568);
    }

    self.window = [[UIWindow alloc] initWithFrame:initialBounds];
    self.window.backgroundColor = [UIColor blackColor];
    self.window.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    UIViewController *vc = [[UIViewController alloc] init];
    vc.view.backgroundColor = [UIColor blackColor];
    vc.view.frame = initialBounds;
    vc.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    // 3. Khởi tạo UIWebView tràn viền toàn màn hình
    self.webView = [[UIWebView alloc] initWithFrame:initialBounds];
    self.webView.delegate = self;
    self.webView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.webView.scalesPageToFit = YES;
    self.webView.allowsInlineMediaPlayback = YES;
    self.webView.mediaPlaybackRequiresUserAction = NO;
    self.webView.backgroundColor = [UIColor blackColor];
    self.webView.opaque = NO;

    // 4. Thêm thao tác vuốt từ trái sang phải để quay lại trang trước (Swipe Back)
    UISwipeGestureRecognizer *swipeRight = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(handleSwipeRight:)];
    swipeRight.direction = UISwipeGestureRecognizerDirectionRight;
    [self.webView addGestureRecognizer:swipeRight];

    // 5. Thêm thao tác chạm 3 ngón tay để tải lại trang (Refresh) khi mạng lag
    UITapGestureRecognizer *threeFingerTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleReload:)];
    threeFingerTap.numberOfTouchesRequired = 3;
    [self.webView addGestureRecognizer:threeFingerTap];

    // 6. Tải trang VSMOV Lite
    NSString *fullURL = [@"https://twilight-resonance-e62a.huynhluan0603." stringByAppendingString:@"workers.dev/"];
    NSURL *url = [NSURL URLWithString:fullURL];
    NSURLRequest *request = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20.0];
    [self.webView loadRequest:request];

    [vc.view addSubview:self.webView];
    self.window.rootViewController = vc;
    [self.window makeKeyAndVisible];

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

// Tự động cập nhật kích thước webView khi xoay ngang/dọc màn hình iPad
- (void)application:(UIApplication *)application didChangeStatusBarOrientation:(UIInterfaceOrientation)oldStatusBarOrientation {
    self.webView.frame = self.window.rootViewController.view.bounds;
}

@end
