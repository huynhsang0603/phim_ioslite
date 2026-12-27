#import "AppDelegate.h"
#import <WebKit/WebKit.h>
#import <AVFoundation/AVFoundation.h>

#import "PlayerViewController.h"

@interface AppDelegate () <WKNavigationDelegate, WKUIDelegate>
@property (strong, nonatomic) WKWebView *webView;
@property (strong, nonatomic) PlayerViewController *activePlayer;

// --- [KHU VỰC 1: KHAI BÁO KÉO REFRESH & VÒNG XOAY ĐƠN] ---
@property (strong, nonatomic) UIRefreshControl *pullRefreshControl;
@property (strong, nonatomic) UIActivityIndicatorView *loadingSpinner;
// --------------------------------------------------------
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] init];
    self.window.backgroundColor = [UIColor blackColor];

    UIViewController *vc = [[UIViewController alloc] init];
    vc.view.backgroundColor = [UIColor blackColor];
    self.window.rootViewController = vc;
    [self.window makeKeyAndVisible];
        [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:nil];
    [[AVAudioSession sharedInstance] setActive:YES error:nil];


    // Cấu hình WKWebView tối ưu cho iOS 10 32-bit
    WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
    config.allowsInlineMediaPlayback = YES;
    if ([config respondsToSelector:@selector(setMediaTypesRequiringUserActionForPlayback:)]) {
        config.mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeNone;
    }

    // Khởi tạo WebView bằng Auto Layout tránh lỗi 32-bit
    self.webView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:config];
    self.webView.translatesAutoresizingMaskIntoConstraints = NO;
    self.webView.navigationDelegate = self;
    self.webView.UIDelegate = self;
    self.webView.backgroundColor = [UIColor blackColor];
    self.webView.opaque = NO;

    // --- [KHU VỰC 2: CẤU HÌNH KÉO TỪ TRÊN XUỐNG ĐỂ REFRESH] ---
    self.webView.scrollView.bounces = YES;
    self.pullRefreshControl = [[UIRefreshControl alloc] init];
    self.pullRefreshControl.tintColor = [UIColor redColor];
    [self.pullRefreshControl addTarget:self action:@selector(handlePullToRefresh:) forControlEvents:UIControlEventValueChanged];
    [self.webView.scrollView addSubview:self.pullRefreshControl];
    // ---------------------------------------------------------

    if ([self.webView respondsToSelector:@selector(setCustomUserAgent:)]) {
        self.webView.customUserAgent = @"Mozilla/5.0 (iPad; CPU OS 10_3_3 like Mac OS X) AppleWebKit/603.3.8 (KHTML, like Gecko) Version/10.0 Mobile/14G60 Safari/602.1 PhimLiteApp";
    }

    [vc.view addSubview:self.webView];

    // Neo 4 cạnh WebView khít màn hình (cách đỉnh 20pt tránh đè thanh trạng thái)
    [NSLayoutConstraint activateConstraints:@[
        [self.webView.topAnchor constraintEqualToAnchor:vc.view.topAnchor constant:20.0],
        [self.webView.bottomAnchor constraintEqualToAnchor:vc.view.bottomAnchor],
        [self.webView.leadingAnchor constraintEqualToAnchor:vc.view.leadingAnchor],
        [self.webView.trailingAnchor constraintEqualToAnchor:vc.view.trailingAnchor]
    ]];

    // --- [KHU VỰC 3: VÒNG XOAY ĐƠN MÀU ĐỎ #E50914 GIỮA MÀN HÌNH] ---
    self.loadingSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    self.loadingSpinner.color = [UIColor colorWithRed:0xE5/255.0 green:0x09/255.0 blue:0x14/255.0 alpha:1.0];
    self.loadingSpinner.center = vc.view.center;
    self.loadingSpinner.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    self.loadingSpinner.hidesWhenStopped = YES;
    [vc.view addSubview:self.loadingSpinner];
    // ---------------------------------------------------------------

    // Thao tác vuốt từ trái sang phải để quay lại trang trước (Đã tắt chạm 3 ngón tay)
    UISwipeGestureRecognizer *swipeRight = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(handleSwipeRight:)];
    swipeRight.direction = UISwipeGestureRecognizerDirectionRight;
    [self.webView addGestureRecognizer:swipeRight];

    // Nạp trang chủ Cloudflare Worker lần đầu
    NSString *fullURL = [@"https://lingering-hat-1d8f.huynhluan0603." stringByAppendingString:@"workers.dev/"];
    NSURL *url = [NSURL URLWithString:fullURL];
    NSURLRequest *request = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestUseProtocolCachePolicy timeoutInterval:20.0];
    [self.webView loadRequest:request];

    return YES;
}

// Hỗ trợ hiển thị hộp thoại alert() từ web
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

// Xử lý vuốt phải quay lại
- (void)handleSwipeRight:(UISwipeGestureRecognizer *)gesture {
    if ([self.webView canGoBack]) {
        [self.webView goBack];
    }
}

// --- [KHU VỰC 4: HÀM BẬT/TẮT LOADING KHI KÉO REFRESH & TẢI TRANG] ---
- (void)handlePullToRefresh:(UIRefreshControl *)sender {
    [self.webView reloadFromOrigin]; // Làm mới nội dung, giữ nguyên lịch sử xem
}

- (void)webView:(WKWebView *)webView didStartProvisionalNavigation:(WKNavigation *)navigation {
    [self.loadingSpinner startAnimating];
}

- (void)webView:(WKWebView *)webView didFinishNavigation:(WKNavigation *)navigation {
    [self.pullRefreshControl endRefreshing];
    [self.loadingSpinner stopAnimating];
}

- (void)webView:(WKWebView *)webView didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {
    [self.pullRefreshControl endRefreshing];
    [self.loadingSpinner stopAnimating];
}
// -------------------------------------------------------------------

// --- [KHU VỰC 5: BẮT LỆNH TỪ WEB (LOADING, DỌN RAM, MỞ PLAYER, TRANG CHỦ)] ---
- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    NSURL *url = navigationAction.request.URL;

    if ([url.scheme isEqualToString:@"phimlite"]) {
        // 5A. Lệnh bật/tắt vòng xoay đơn từ nút Trang chủ trên web (phimlite://loading?show=1 hoặc 0)
        if ([url.host isEqualToString:@"loading"]) {
            BOOL show = [url.query isEqualToString:@"show=1"];
            if (show) {
                [self.loadingSpinner startAnimating];
            } else {
                [self.loadingSpinner stopAnimating];
            }
            decisionHandler(WKNavigationActionPolicyCancel);
            return;
        }

        // 5B. Lệnh Dọn RAM sâu từ nút Dọn RAM (phimlite://clearram)
        if ([url.host isEqualToString:@"clearram"]) {
            [self.loadingSpinner startAnimating];

            if (self.activePlayer) {
                [self.activePlayer handleCloseTapped];
                self.activePlayer = nil;
            }
            [[NSURLCache sharedURLCache] removeAllCachedResponses];
            // Chỉ xóa Disk & Memory Cache, KHÔNG xóa LocalStorage để giữ nguyên lịch sử xem
            NSSet *types = [NSSet setWithObjects:WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache, nil];
            [[WKWebsiteDataStore defaultDataStore] removeDataOfTypes:types modifiedSince:[NSDate dateWithTimeIntervalSince1970:0] completionHandler:^{
                NSString *fullURL = [@"https://lingering-hat-1d8f.huynhluan0603." stringByAppendingString:@"workers.dev/"];
                NSURL *home = [NSURL URLWithString:fullURL];
                [webView loadRequest:[NSURLRequest requestWithURL:home cachePolicy:NSURLRequestReloadIgnoringLocalAndRemoteCacheData timeoutInterval:20.0]];
            }];
            decisionHandler(WKNavigationActionPolicyCancel);
            return;
        }

        // 5C. Lệnh mở trình phát video Native (phimlite://play?data=...)
        NSString *query = url.query;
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

    // 5D. Nếu bấm thẻ link quay về đường dẫn gốc "/" thì ép tải mới không dùng cache cũ
    if (navigationAction.navigationType == WKNavigationTypeLinkActivated && [url.path isEqualToString:@"/"]) {
        NSURLRequest *freshReq = [NSURLRequest requestWithURL:url cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:20.0];
        [webView loadRequest:freshReq];
        decisionHandler(WKNavigationActionPolicyCancel);
        return;
    }

    decisionHandler(WKNavigationActionPolicyAllow);
}
- (void)applicationWillEnterForeground:(UIApplication *)application {
    [[AVAudioSession sharedInstance] setActive:YES error:nil];
}

@end
