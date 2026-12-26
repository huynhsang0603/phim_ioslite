#import "AppDelegate.h"
#import <WebKit/WebKit.h>
#import "PlayerViewController.h"
@interface AppDelegate () <WKNavigationDelegate, WKUIDelegate>
@property (strong, nonatomic) WKWebView *webView;
@property (strong, nonatomic) PlayerViewController *activePlayer;
@property (strong, nonatomic) UIRefreshControl *pullRefreshControl;

@end


@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] init];
    self.window.backgroundColor = [UIColor blackColor];

    UIViewController *vc = [[UIViewController alloc] init];
    vc.view.backgroundColor = [UIColor blackColor];
    self.window.rootViewController = vc;
    [self.window makeKeyAndVisible];

    // Cấu hình WKWebView tối ưu cho iOS 10 32-bit (Tự chuyển tập mượt, không tràn RAM)
    WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
    config.allowsInlineMediaPlayback = YES;
    if ([config respondsToSelector:@selector(setMediaTypesRequiringUserActionForPlayback:)]) {
    config.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
}


    // Dùng CGRectZero + Auto Layout để tránh lỗi _objc_msgSend_stret trên kiến trúc 32-bit
    self.webView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:config];
    self.webView.translatesAutoresizingMaskIntoConstraints = NO;
    self.webView.navigationDelegate = self;
    self.webView.UIDelegate = self;
    self.webView.backgroundColor = [UIColor blackColor];
    self.webView.opaque = NO;

self.webView.scrollView.bounces = YES;
self.pullRefreshControl = [[UIRefreshControl alloc] init];
self.pullRefreshControl.tintColor = [UIColor redColor];
[self.pullRefreshControl addTarget:self action:@selector(handlePullToRefresh:) forControlEvents:UIControlEventValueChanged];
[self.webView.scrollView addSubview:self.pullRefreshControl];

    if ([self.webView respondsToSelector:@selector(setCustomUserAgent:)]) {
        self.webView.customUserAgent = @"Mozilla/5.0 (iPad; CPU OS 10_3_3 like Mac OS X) AppleWebKit/603.3.8 (KHTML, like Gecko) Version/10.0 Mobile/14G60 Safari/602.1 PhimLiteApp";

    }

    [vc.view addSubview:self.webView];

    // Neo 4 cạnh của WebView khít màn hình (cách đỉnh 20pt tránh đè thanh pin/sóng)
    [NSLayoutConstraint activateConstraints:@[
        [self.webView.topAnchor constraintEqualToAnchor:vc.view.topAnchor constant:20.0],
        [self.webView.bottomAnchor constraintEqualToAnchor:vc.view.bottomAnchor],
        [self.webView.leadingAnchor constraintEqualToAnchor:vc.view.leadingAnchor],
        [self.webView.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor]
    ]];

    // Giữ nguyên thao tác vuốt phải để quay lại và chạm 3 ngón tay để tải lại trang
    UISwipeGestureRecognizer *swipeRight = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(handleSwipeRight:)];
    swipeRight.direction = UISwipeGestureRecognizerDirectionRight;
    [self.webView addGestureRecognizer:swipeRight];

    UITapGestureRecognizer *threeFingerTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleReload:)];
    threeFingerTap.numberOfTouchesRequired = 3;
    [self.webView addGestureRecognizer:threeFingerTap];

    NSString *fullURL = [@"https://lingering-hat-1d8f.huynhluan0603." stringByAppendingString:@"workers.dev/"];
    NSURL *url = [NSURL URLWithString:fullURL];
    NSURLRequest *request = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestUseProtocolCachePolicy timeoutInterval:20.0];
    [self.webView loadRequest:request];

    return YES;
}

// Hỗ trợ hiển thị thông báo alert() từ nút Dọn RAM / Xóa lịch sử
- (void)webView:(WKWebView *)webView runJavaScriptAlertPanelWithMessage:(NSString *)message initiatedByFrame:(WKFrameInfo *)frame completionHandler:(void (^)(void))completionHandler {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:nil message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        completionHandler();
    }]];
    [self.window.rootViewController presentViewController:alert animated:YES completion:nil];
}

// Tự động nạp lại trang nếu tiến trình WebContent của iOS 10 bị thu hồi RAM khi chạy ngầm
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)webView {
    [webView reload];
}

- (void)handleSwipeRight:(UISwipeGestureRecognizer *)gesture {
    if ([self.webView canGoBack]) {
        [self.webView goBack];
    }
}

- (void)handleReload:(UITapGestureRecognizer *)gesture {
    [self.webView reload];
}
- (void)handlePullToRefresh:(UIRefreshControl *)sender {
    [self.webView reloadFromOrigin];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    [self.pullRefreshControl endRefreshing];
}

- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    NSURL *url = navigationAction.request.URL;
    if ([url.scheme isEqualToString:@"phimlite"]) {
        NSString *query = url.query;
        if ([url.host isEqualToString:@"clearram"]) {
    if (self.activePlayer) {
        [self.activePlayer handleCloseTapped];
        self.activePlayer = nil;
    }
    [[NSURLCache sharedURLCache] removeAllCachedResponses];
    NSSet *types = [NSSet setWithObjects:WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache, nil];
    [[WKWebsiteDataStore defaultDataStore] removeDataOfTypes:types modifiedSince:[NSDate dateWithTimeIntervalSince1970:0] completionHandler:^{
        NSURL *home = [NSURL URLWithString:@"https://workers.dev"];
        [webView loadRequest:[NSURLRequest requestWithURL:home cachePolicy:NSURLRequestReloadIgnoringLocalAndRemoteCacheData timeoutInterval:20.0]];
    }];
    decisionHandler(WKNavigationActionPolicyCancel);
    return;
}

        if ([query hasPrefix:@"data="]) {
            NSString *encoded = [query substringFromIndex:5];
            NSString *jsonStr = [encoded stringByRemovingPercentEncoding];
            NSData *data = [jsonStr dataUsingEncoding:NSUTF8StringEncoding];
            NSDictionary *dict = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
           if (dict) {
    if (self.activePlayer) {
        [self.activePlayer handleCloseTapped];
        self.activePlayer = nil;
    }
    PlayerViewController *pvc = [[PlayerViewController alloc] init];
    self.activePlayer = pvc;
    UIViewController *root = self.window.rootViewController;
    [root addChildViewController:pvc];
    pvc.view.frame = root.view.bounds;
    [root.view addSubview:pvc.view];
    [pvc didMoveToParentViewController:root];
    [pvc loadNewPayload:dict];
}
        }
        decisionHandler(WKNavigationActionPolicyCancel);
        return;
    }
    decisionHandler(WKNavigationActionPolicyAllow);
}

@end
