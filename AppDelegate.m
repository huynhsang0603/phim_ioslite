#import "AppDelegate.h"
#import <WebKit/WebKit.h>
#import <AVKit/AVKit.h>
#import <AVFoundation/AVFoundation.h>

@interface AppDelegate () <WKNavigationDelegate, WKUIDelegate>
@property (strong, nonatomic) WKWebView *webView;
@property (weak, nonatomic) AVPlayerViewController *currentPlayerVC;
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] init];
    self.window.backgroundColor = [UIColor blackColor];

    UIViewController *vc = [[UIViewController alloc] init];
    vc.view.backgroundColor = [UIColor blackColor];
    self.window.rootViewController = vc;
    [self.window makeKeyAndVisible];

    // Cấu hình Audio Session để phát âm thanh kể cả khi gạt nút im lặng trên iPad/iPhone
    [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:nil];
    [[AVAudioSession sharedInstance] setActive:YES error:nil];

    // Cấu hình WKWebView tối ưu cho iOS 10 32-bit
    WKWebViewConfiguration *config = [[WKWebViewConfiguration alloc] init];
    config.allowsInlineMediaPlayback = YES;
    if ([config respondsToSelector:@selector(setRequiresUserActionForMediaPlayback:)]) {
        config.requiresUserActionForMediaPlayback = NO;
    }

    // Dùng CGRectZero + Auto Layout để tránh lỗi _objc_msgSend_stret trên kiến trúc 32-bit
    self.webView = [[WKWebView alloc] initWithFrame:CGRectZero configuration:config];
    self.webView.translatesAutoresizingMaskIntoConstraints = NO;
    self.webView.navigationDelegate = self;
    self.webView.UIDelegate = self;
    self.webView.backgroundColor = [UIColor blackColor];
    self.webView.opaque = NO;
    self.webView.scrollView.bounces = NO;

    // Thêm chữ ký PhimLiteApp vào User-Agent để web nhận diện đang chạy trong app .deb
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

    // Thao tác vuốt phải để quay lại và chạm 3 ngón tay để tải lại trang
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

// Bắt đường dẫn avplayer://play?url=... từ trang web để mở trình phát gốc AVPlayerViewController
- (void)webView:(WKWebView *)webView decidePolicyForNavigationAction:(WKNavigationAction *)navigationAction decisionHandler:(void (^)(WKNavigationActionPolicy))decisionHandler {
    NSURL *url = navigationAction.request.URL;
    if ([url.scheme isEqualToString:@"avplayer"]) {
        [self openNativeAVPlayerFromURL:url];
        decisionHandler(WKNavigationActionPolicyCancel);
        return;
    }
    decisionHandler(WKNavigationActionPolicyAllow);
}

// Khởi chạy AVPlayerViewController toàn màn hình
- (void)openNativeAVPlayerFromURL:(NSURL *)schemeURL {
    NSURLComponents *components = [NSURLComponents componentsWithURL:schemeURL resolvingAgainstBaseURL:NO];
    NSString *videoUrlStr = nil;
    for (NSURLQueryItem *item in components.queryItems) {
        if ([item.name isEqualToString:@"url"]) {
            videoUrlStr = item.value;
            break;
        }
    }
    if (!videoUrlStr || videoUrlStr.length == 0) return;

    NSURL *videoURL = [NSURL URLWithString:videoUrlStr];
    if (!videoURL) return;

    // Xóa observer cũ nếu đang chuyển tập liên tục
    [[NSNotificationCenter defaultCenter] removeObserver:self name:AVPlayerItemDidPlayToEndTimeNotification object:nil];

    AVPlayerItem *playerItem = [AVPlayerItem playerItemWithURL:videoURL];
    AVPlayer *player = [AVPlayer playerWithPlayerItem:playerItem];

    // Lắng nghe khi phát hết tập hiện tại để tự chuyển sang tập tiếp theo
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(playerDidFinishPlaying:)
                                                 name:AVPlayerItemDidPlayToEndTimeNotification
                                               object:playerItem];

    // Nếu trình phát AVPlayer đang mở sẵn (do tự chuyển tập), chỉ cần thay luồng video mới vào
    if (self.currentPlayerVC && self.currentPlayerVC.presentingViewController) {
        [self.currentPlayerVC.player pause];
        self.currentPlayerVC.player = player;
        [player play];
        return;
    }

    AVPlayerViewController *playerVC = [[AVPlayerViewController alloc] init];
    playerVC.player = player;
    self.currentPlayerVC = playerVC;

    [self.window.rootViewController presentViewController:playerVC animated:YES completion:^{
        [player play];
    }];
}

// Tự động gọi hàm chuyển tập trên giao diện web khi AVPlayer chiếu hết phim
- (void)playerDidFinishPlaying:(NSNotification *)notification {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.webView evaluateJavaScript:@"if (typeof autoNextEp !== 'undefined' && autoNextEp) { playEp(curEpIdx + 1); }" completionHandler:nil];
    });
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

@end
