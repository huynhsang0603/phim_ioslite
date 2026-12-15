//Phần 1: Khai báo biến, khởi tạo dữ liệu & khung phát video

#import "PlayerViewController.h"
#import <AVFoundation/AVFoundation.h>

@interface PlayerViewController () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>

// --- DỮ LIỆU PHIM & TẬP ---
@property (nonatomic, strong) NSArray<NSDictionary *> *servers;
@property (nonatomic, assign) NSInteger currentServerIndex;
@property (nonatomic, assign) NSInteger currentEpisodeIndex;
@property (nonatomic, copy) NSString *currentPlayingURL;
@property (nonatomic, assign) NSInteger saveTickCounter;

// --- TRÌNH PHÁT VIDEO & TRẠNG THÁI ---
@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, strong) AVPlayerLayer *playerLayer;
@property (nonatomic, strong) id timeObserver;
@property (nonatomic, assign) BOOL isSeeking;
@property (nonatomic, assign) BOOL controlsVisible;
@property (nonatomic, assign) BOOL drawerVisible;
@property (nonatomic, assign) BOOL isPiPMode;          // Trạng thái thu nhỏ PiP
@property (nonatomic, assign) float currentRate;
@property (nonatomic, strong) NSURLSessionDataTask *m3u8Task;

// --- KHUNG CHỨA CHÍNH ---
@property (nonatomic, strong) UIView *playerContainer;
@property (nonatomic, strong) UIView *controlsOverlay;
@property (nonatomic, strong) UIActivityIndicatorView *loadingSpinner;
@property (nonatomic, strong) UIButton *pipExpandBtn;        // Nút phóng to lại khi đang ở chế độ PiP

// --- THANH TRÊN CÙNG (TOP BAR) ---
@property (nonatomic, strong) UIView *topBar;
@property (nonatomic, strong) UIButton *closeBtn;
@property (nonatomic, strong) UIButton *pipBtn;              // Nút thu nhỏ PiP góc trên
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *hlsBadgeLabel;
@property (nonatomic, strong) UIButton *speedBtn;

// --- CỤM 5 NÚT TRÒN GIỮA MÀN HÌNH ---
@property (nonatomic, strong) UIView *centerControlsView;
@property (nonatomic, strong) UIButton *prevEpBtn;
@property (nonatomic, strong) UIButton *rewindBtn;
@property (nonatomic, strong) UIButton *playPauseBtn;
@property (nonatomic, strong) UIButton *forwardBtn;
@property (nonatomic, strong) UIButton *nextEpBtn;

// --- THANH DƯỚI CÙNG (BOTTOM BAR) ---
@property (nonatomic, strong) UIView *bottomBar;
@property (nonatomic, strong) UILabel *currentTimeLabel;
@property (nonatomic, strong) UISlider *progressSlider;
@property (nonatomic, strong) UILabel *durationLabel;
@property (nonatomic, strong) UIButton *toggleDrawerBtn;

// --- BẢNG CHỌN SERVER & DANH SÁCH TẬP ---
@property (nonatomic, strong) UIView *drawerView;
@property (nonatomic, strong) UIScrollView *serverScrollView;
@property (nonatomic, strong) UICollectionView *episodeCollectionView;

@end

@implementation PlayerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.controlsVisible = YES;
    self.drawerVisible = NO;
    self.isPiPMode = NO;
    self.currentRate = 1.0f;
    
    // Cho phép phát tiếng ngay cả khi gạt nút im lặng
    [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:nil];
    [[AVAudioSession sharedInstance] setActive:YES error:nil];
    
    if (self.serverList.count > 0) {
        self.servers = self.serverList;
    } else if (self.episodes.count > 0) {
        self.servers = @[@{@"server_name": @"Vietsub", @"server_data": self.episodes}];
    } else {
        self.servers = @[];
    }
    
    self.currentServerIndex = MAX(0, MIN(self.initialServerIndex, (NSInteger)self.servers.count - 1));
    self.currentEpisodeIndex = MAX(0, self.initialEpisodeIndex);
    
    [self setupPlayerView];
    [self setupControlsUI];
    [self setupDrawerUI];
    [self setupGestures];
    
    if (self.servers.count > 0) {
        [self loadEpisodeAtIndex:self.currentEpisodeIndex];
    } else if (self.videoURL.length > 0) {
        [self playStreamURL:self.videoURL];
    }
    
    [self scheduleAutoHideControls];
}

- (void)dealloc {
    [self.m3u8Task cancel];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    if (self.timeObserver && self.player) {
        [self.player removeTimeObserver:self.timeObserver];
        self.timeObserver = nil;
    }
    [self.player pause];
    self.player = nil;
}

- (BOOL)prefersStatusBarHidden {
    return !self.isPiPMode;
}

// =========================================================================
// [KHU VỰC 1]: KHUNG VIDEO & NÚT PHÓNG TO KHI THU NHỎ PiP
// =========================================================================
- (void)setupPlayerView {
    self.playerContainer = [[UIView alloc] initWithFrame:self.view.bounds];
    self.playerContainer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.playerContainer.backgroundColor = [UIColor blackColor];
    self.playerContainer.layer.masksToBounds = YES;
    [self.view addSubview:self.playerContainer];
    
    self.playerLayer = [AVPlayerLayer playerLayerWithPlayer:nil];
    self.playerLayer.frame = self.playerContainer.bounds;
    self.playerLayer.videoGravity = AVLayerVideoGravityResizeAspect;
    [self.playerContainer.layer addSublayer:self.playerLayer];
    
    self.loadingSpinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    self.loadingSpinner.center = self.playerContainer.center;
    self.loadingSpinner.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.playerContainer addSubview:self.loadingSpinner];
    
    // Nút phóng to lại toàn màn hình (chỉ hiện khi đang thu nhỏ PiP)
    self.pipExpandBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.pipExpandBtn.frame = CGRectMake(8, 8, 32, 32);
    self.pipExpandBtn.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.8];
    self.pipExpandBtn.layer.cornerRadius = 16;
    [self.pipExpandBtn setTitle:@"⤢" forState:UIControlStateNormal];
    [self.pipExpandBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.pipExpandBtn.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    self.pipExpandBtn.hidden = YES;
    [self.pipExpandBtn addTarget:self action:@selector(togglePiPMode) forControlEvents:UIControlEventTouchUpInside];
    [self.playerContainer addSubview:self.pipExpandBtn];
}

//Phần 2: Giao diện Top Bar (có nút PiP), 5 nút giữa & Bottom Bar
// =========================================================================
// [KHU VỰC 2]: GIAO DIỆN ĐIỀU KHIỂN
// =========================================================================
- (void)setupControlsUI {
    self.controlsOverlay = [[UIView alloc] initWithFrame:self.view.bounds];
    self.controlsOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.controlsOverlay.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.25];
    [self.view addSubview:self.controlsOverlay];
    
    // 2A. THANH TRÊN CÙNG (TOP BAR)
    self.topBar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 64)];
    self.topBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.controlsOverlay addSubview:self.topBar];
    
    // Nút Đóng (X)
    self.closeBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.closeBtn.frame = CGRectMake(16, 14, 38, 38);
    self.closeBtn.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.85];
    self.closeBtn.layer.cornerRadius = 19;
    self.closeBtn.layer.borderWidth = 1.0;
    self.closeBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.25].CGColor;
    [self.closeBtn setTitle:@"✕" forState:UIControlStateNormal];
    [self.closeBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.closeBtn.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium];
    [self.closeBtn addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.topBar addSubview:self.closeBtn];
    
    // Nút Thu nhỏ PiP (nằm cạnh nút X)
    self.pipBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.pipBtn.frame = CGRectMake(62, 14, 38, 38);
    self.pipBtn.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.85];
    self.pipBtn.layer.cornerRadius = 19;
    self.pipBtn.layer.borderWidth = 1.0;
    self.pipBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.25].CGColor;
    [self.pipBtn setTitle:@"⧉" forState:UIControlStateNormal];
    [self.pipBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.pipBtn.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium];
    [self.pipBtn addTarget:self action:@selector(togglePiPMode) forControlEvents:UIControlEventTouchUpInside];
    [self.topBar addSubview:self.pipBtn];
    
    // Nút Tốc độ phát (1.0x)
    CGFloat rightEdge = self.topBar.bounds.size.width - 16;
    self.speedBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.speedBtn.frame = CGRectMake(rightEdge - 56, 16, 56, 34);
    self.speedBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    self.speedBtn.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.85];
    self.speedBtn.layer.cornerRadius = 17;
    self.speedBtn.layer.borderWidth = 1.0;
    self.speedBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.2].CGColor;
    [self.speedBtn setTitle:@"1.0x" forState:UIControlStateNormal];
    [self.speedBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.speedBtn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [self.speedBtn addTarget:self action:@selector(speedTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.topBar addSubview:self.speedBtn];
    
    
    // Tiêu đề phim (mở rộng sát tới nút 1.0x)
    self.titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(110, 14, self.speedBtn.frame.origin.x - 122, 38)];
    self.titleLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.titleLabel.textColor = [UIColor whiteColor];
    self.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    self.titleLabel.text = self.movieTitle ?: @"Đang phát";
    [self.topBar addSubview:self.titleLabel];
    
    // 2B. CỤM 5 NÚT TRÒN GIỮA MÀN HÌNH
    CGFloat centerW = 360;
    CGFloat centerH = 76;
    self.centerControlsView = [[UIView alloc] initWithFrame:CGRectMake((self.view.bounds.size.width - centerW) / 2.0, (self.view.bounds.size.height - centerH) / 2.0, centerW, centerH)];
    self.centerControlsView.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.controlsOverlay addSubview:self.centerControlsView];
    
    self.prevEpBtn    = [self createCircleButtonWithFrame:CGRectMake(8, 16, 44, 44)   title:@"⏮"  fontSize:15 action:@selector(prevEpisodeTapped)];
    self.rewindBtn    = [self createCircleButtonWithFrame:CGRectMake(68, 12, 52, 52)  title:@"↺10" fontSize:14 action:@selector(rewindTapped)];
    self.playPauseBtn = [self createCircleButtonWithFrame:CGRectMake(144, 4, 68, 68)  title:@"❚❚"  fontSize:24 action:@selector(playPauseTapped)];
    self.forwardBtn   = [self createCircleButtonWithFrame:CGRectMake(236, 12, 52, 52) title:@"10↻" fontSize:14 action:@selector(forwardTapped)];
    self.nextEpBtn    = [self createCircleButtonWithFrame:CGRectMake(304, 16, 44, 44) title:@"⏭"  fontSize:15 action:@selector(nextEpisodeTapped)];
    
    [self.centerControlsView addSubview:self.prevEpBtn];
    [self.centerControlsView addSubview:self.rewindBtn];
    [self.centerControlsView addSubview:self.playPauseBtn];
    [self.centerControlsView addSubview:self.forwardBtn];
    [self.centerControlsView addSubview:self.nextEpBtn];
    
    // 2C. THANH DƯỚI CÙNG (BOTTOM BAR)
    CGFloat bottomH = 54;
    self.bottomBar = [[UIView alloc] initWithFrame:CGRectMake(0, self.view.bounds.size.height - bottomH, self.view.bounds.size.width, bottomH)];
    self.bottomBar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    self.bottomBar.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.85];
    [self.controlsOverlay addSubview:self.bottomBar];
    
    self.currentTimeLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 12, 52, 30)];
    self.currentTimeLabel.text = @"00:00";
    self.currentTimeLabel.textColor = [UIColor whiteColor];
    self.currentTimeLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
    self.currentTimeLabel.textAlignment = NSTextAlignmentCenter;
    [self.bottomBar addSubview:self.currentTimeLabel];
    
    self.toggleDrawerBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.toggleDrawerBtn.frame = CGRectMake(self.bottomBar.bounds.size.width - 88, 10, 72, 34);
    self.toggleDrawerBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    self.toggleDrawerBtn.backgroundColor = [UIColor colorWithWhite:0.22 alpha:0.9];
    self.toggleDrawerBtn.layer.cornerRadius = 17;
    [self.toggleDrawerBtn setTitle:@"≡ Tập" forState:UIControlStateNormal];
    [self.toggleDrawerBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.toggleDrawerBtn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [self.toggleDrawerBtn addTarget:self action:@selector(toggleDrawerTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.bottomBar addSubview:self.toggleDrawerBtn];
    
    self.durationLabel = [[UILabel alloc] initWithFrame:CGRectMake(self.toggleDrawerBtn.frame.origin.x - 58, 12, 52, 30)];
    self.durationLabel.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    self.durationLabel.text = @"00:00";
    self.durationLabel.textColor = [UIColor lightGrayColor];
    self.durationLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
    self.durationLabel.textAlignment = NSTextAlignmentCenter;
    [self.bottomBar addSubview:self.durationLabel];
    
    CGFloat sliderX = 74;
    CGFloat sliderW = self.durationLabel.frame.origin.x - sliderX - 6;
    self.progressSlider = [[UISlider alloc] initWithFrame:CGRectMake(sliderX, 12, sliderW, 30)];
    self.progressSlider.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.progressSlider.minimumTrackTintColor = [UIColor colorWithRed:0.18 green:0.80 blue:0.44 alpha:1.0];
    self.progressSlider.maximumTrackTintColor = [UIColor colorWithWhite:1.0 alpha:0.3];
    
    UIImage *thumbImg = [self circleImageWithSize:CGSizeMake(11, 11) color:[UIColor whiteColor]];
    [self.progressSlider setThumbImage:thumbImg forState:UIControlStateNormal];
    [self.progressSlider setThumbImage:thumbImg forState:UIControlStateHighlighted];
    
    [self.progressSlider addTarget:self action:@selector(sliderTouchDown) forControlEvents:UIControlEventTouchDown];
    [self.progressSlider addTarget:self action:@selector(sliderValueChanged) forControlEvents:UIControlEventValueChanged];
    [self.progressSlider addTarget:self action:@selector(sliderTouchUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [self.bottomBar addSubview:self.progressSlider];
}
//// =========================================================================
// [KHU VỰC 2]: GIAO DIỆN ĐIỀU KHIỂN
// =========================================================================
- (void)setupControlsUI {
    self.controlsOverlay = [[UIView alloc] initWithFrame:self.view.bounds];
    self.controlsOverlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.controlsOverlay.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.25];
    [self.view addSubview:self.controlsOverlay];
    
    // 2A. THANH TRÊN CÙNG (TOP BAR)
    self.topBar = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 64)];
    self.topBar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.controlsOverlay addSubview:self.topBar];
    
    // Nút Đóng (X)
    self.closeBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.closeBtn.frame = CGRectMake(16, 14, 38, 38);
    self.closeBtn.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.85];
    self.closeBtn.layer.cornerRadius = 19;
    self.closeBtn.layer.borderWidth = 1.0;
    self.closeBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.25].CGColor;
    [self.closeBtn setTitle:@"✕" forState:UIControlStateNormal];
    [self.closeBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.closeBtn.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium];
    [self.closeBtn addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.topBar addSubview:self.closeBtn];
    
    // Nút Thu nhỏ PiP (nằm cạnh nút X)
    self.pipBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.pipBtn.frame = CGRectMake(62, 14, 38, 38);
    self.pipBtn.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.85];
    self.pipBtn.layer.cornerRadius = 19;
    self.pipBtn.layer.borderWidth = 1.0;
    self.pipBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.25].CGColor;
    [self.pipBtn setTitle:@"⧉" forState:UIControlStateNormal];
    [self.pipBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.pipBtn.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightMedium];
    [self.pipBtn addTarget:self action:@selector(togglePiPMode) forControlEvents:UIControlEventTouchUpInside];
    [self.topBar addSubview:self.pipBtn];
    
    // Nút Tốc độ phát (1.0x)
    CGFloat rightEdge = self.topBar.bounds.size.width - 16;
    self.speedBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.speedBtn.frame = CGRectMake(rightEdge - 56, 16, 56, 34);
    self.speedBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    self.speedBtn.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.85];
    self.speedBtn.layer.cornerRadius = 17;
    self.speedBtn.layer.borderWidth = 1.0;
    self.speedBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.2].CGColor;
    [self.speedBtn setTitle:@"1.0x" forState:UIControlStateNormal];
    [self.speedBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.speedBtn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [self.speedBtn addTarget:self action:@selector(speedTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.topBar addSubview:self.speedBtn];
    
    // Nhãn HLS (bỏ quảng cáo)
    self.hlsBadgeLabel = [[UILabel alloc] initWithFrame:CGRectMake(rightEdge - 56 - 158, 16, 150, 34)];
    self.hlsBadgeLabel.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    self.hlsBadgeLabel.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.85];
    self.hlsBadgeLabel.layer.cornerRadius = 17;
    self.hlsBadgeLabel.layer.masksToBounds = YES;
    self.hlsBadgeLabel.layer.borderWidth = 1.0;
    self.hlsBadgeLabel.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.2].CGColor;
    self.hlsBadgeLabel.text = @"HLS (bỏ quảng cáo)";
    self.hlsBadgeLabel.textColor = [UIColor whiteColor];
    self.hlsBadgeLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    self.hlsBadgeLabel.textAlignment = NSTextAlignmentCenter;
    [self.topBar addSubview:self.hlsBadgeLabel];
    
    // Tiêu đề phim
    self.titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(110, 14, self.hlsBadgeLabel.frame.origin.x - 120, 38)];
    self.titleLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.titleLabel.textColor = [UIColor whiteColor];
    self.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    self.titleLabel.text = self.movieTitle ?: @"Đang phát";
    [self.topBar addSubview:self.titleLabel];
    
    // 2B. CỤM 5 NÚT TRÒN GIỮA MÀN HÌNH
    CGFloat centerW = 360;
    CGFloat centerH = 76;
    self.centerControlsView = [[UIView alloc] initWithFrame:CGRectMake((self.view.bounds.size.width - centerW) / 2.0, (self.view.bounds.size.height - centerH) / 2.0, centerW, centerH)];
    self.centerControlsView.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.controlsOverlay addSubview:self.centerControlsView];
    
    self.prevEpBtn    = [self createCircleButtonWithFrame:CGRectMake(8, 16, 44, 44)   title:@"⏮"  fontSize:15 action:@selector(prevEpisodeTapped)];
    self.rewindBtn    = [self createCircleButtonWithFrame:CGRectMake(68, 12, 52, 52)  title:@"↺10" fontSize:14 action:@selector(rewindTapped)];
    self.playPauseBtn = [self createCircleButtonWithFrame:CGRectMake(144, 4, 68, 68)  title:@"❚❚"  fontSize:24 action:@selector(playPauseTapped)];
    self.forwardBtn   = [self createCircleButtonWithFrame:CGRectMake(236, 12, 52, 52) title:@"10↻" fontSize:14 action:@selector(forwardTapped)];
    self.nextEpBtn    = [self createCircleButtonWithFrame:CGRectMake(304, 16, 44, 44) title:@"⏭"  fontSize:15 action:@selector(nextEpisodeTapped)];
    
    [self.centerControlsView addSubview:self.prevEpBtn];
    [self.centerControlsView addSubview:self.rewindBtn];
    [self.centerControlsView addSubview:self.playPauseBtn];
    [self.centerControlsView addSubview:self.forwardBtn];
    [self.centerControlsView addSubview:self.nextEpBtn];
    
    // 2C. THANH DƯỚI CÙNG (BOTTOM BAR)
    CGFloat bottomH = 54;
    self.bottomBar = [[UIView alloc] initWithFrame:CGRectMake(0, self.view.bounds.size.height - bottomH, self.view.bounds.size.width, bottomH)];
    self.bottomBar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    self.bottomBar.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.85];
    [self.controlsOverlay addSubview:self.bottomBar];
    
    self.currentTimeLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 12, 52, 30)];
    self.currentTimeLabel.text = @"00:00";
    self.currentTimeLabel.textColor = [UIColor whiteColor];
    self.currentTimeLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
    self.currentTimeLabel.textAlignment = NSTextAlignmentCenter;
    [self.bottomBar addSubview:self.currentTimeLabel];
    
    self.toggleDrawerBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.toggleDrawerBtn.frame = CGRectMake(self.bottomBar.bounds.size.width - 88, 10, 72, 34);
    self.toggleDrawerBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    self.toggleDrawerBtn.backgroundColor = [UIColor colorWithWhite:0.22 alpha:0.9];
    self.toggleDrawerBtn.layer.cornerRadius = 17;
    [self.toggleDrawerBtn setTitle:@"≡ Tập" forState:UIControlStateNormal];
    [self.toggleDrawerBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.toggleDrawerBtn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    [self.toggleDrawerBtn addTarget:self action:@selector(toggleDrawerTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.bottomBar addSubview:self.toggleDrawerBtn];
    
    self.durationLabel = [[UILabel alloc] initWithFrame:CGRectMake(self.toggleDrawerBtn.frame.origin.x - 58, 12, 52, 30)];
    self.durationLabel.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    self.durationLabel.text = @"00:00";
    self.durationLabel.textColor = [UIColor lightGrayColor];
    self.durationLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
    self.durationLabel.textAlignment = NSTextAlignmentCenter;
    [self.bottomBar addSubview:self.durationLabel];
    
    CGFloat sliderX = 74;
    CGFloat sliderW = self.durationLabel.frame.origin.x - sliderX - 6;
    self.progressSlider = [[UISlider alloc] initWithFrame:CGRectMake(sliderX, 12, sliderW, 30)];
    self.progressSlider.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.progressSlider.minimumTrackTintColor = [UIColor colorWithRed:0.18 green:0.80 blue:0.44 alpha:1.0];
    self.progressSlider.maximumTrackTintColor = [UIColor colorWithWhite:1.0 alpha:0.3];
    
    UIImage *thumbImg = [self circleImageWithSize:CGSizeMake(11, 11) color:[UIColor whiteColor]];
    [self.progressSlider setThumbImage:thumbImg forState:UIControlStateNormal];
    [self.progressSlider setThumbImage:thumbImg forState:UIControlStateHighlighted];
    
    [self.progressSlider addTarget:self action:@selector(sliderTouchDown) forControlEvents:UIControlEventTouchDown];
    [self.progressSlider addTarget:self action:@selector(sliderValueChanged) forControlEvents:UIControlEventValueChanged];
    [self.progressSlider addTarget:self action:@selector(sliderTouchUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [self.bottomBar addSubview:self.progressSlider];
}
//Phần 3A: Dựng bảng chọn Server & Lưới danh sách tập
// =========================================================================
// [KHU VỰC 3]: BẢNG CHỌN SERVER & DANH SÁCH TẬP
// =========================================================================
static PlayerViewController *sActivePiPPlayer = nil; // Giữ trình phát sống trên UIWindow khi chạy PiP

- (void)setupDrawerUI {
    CGFloat topOffset = 64;
    CGFloat bottomOffset = 54;
    CGFloat drawerH = self.view.bounds.size.height - topOffset - bottomOffset;
    
    self.drawerView = [[UIView alloc] initWithFrame:CGRectMake(0, topOffset, self.view.bounds.size.width, drawerH)];
    self.drawerView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.drawerView.backgroundColor = [UIColor colorWithRed:0.08 green:0.09 blue:0.10 alpha:0.96];
    self.drawerView.hidden = YES;
    [self.view insertSubview:self.drawerView belowSubview:self.bottomBar];
    
    UIView *divider = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.drawerView.bounds.size.width, 0.5)];
    divider.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    divider.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.15];
    [self.drawerView addSubview:divider];
    
    self.serverScrollView = [[UIScrollView alloc] initWithFrame:CGRectMake(16, 10, self.drawerView.bounds.size.width - 32, 38)];
    self.serverScrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.serverScrollView.showsHorizontalScrollIndicator = NO;
    [self.drawerView addSubview:self.serverScrollView];
    
    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.minimumInteritemSpacing = 8;
    layout.minimumLineSpacing = 10;
    layout.sectionInset = UIEdgeInsetsMake(8, 16, 16, 16);
    
    self.episodeCollectionView = [[UICollectionView alloc] initWithFrame:CGRectMake(0, 56, self.drawerView.bounds.size.width, self.drawerView.bounds.size.height - 56) collectionViewLayout:layout];
    self.episodeCollectionView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.episodeCollectionView.backgroundColor = [UIColor clearColor];
    self.episodeCollectionView.dataSource = self;
    self.episodeCollectionView.delegate = self;
    [self.episodeCollectionView registerClass:[UICollectionViewCell class] forCellWithReuseIdentifier:@"EpCell"];
    [self.drawerView addSubview:self.episodeCollectionView];
    
    [self rebuildServerTabs];
}

- (void)rebuildServerTabs {
    for (UIView *sub in self.serverScrollView.subviews) {
        [sub removeFromSuperview];
    }
    
    CGFloat xOffset = 0;
    for (NSInteger i = 0; i < self.servers.count; i++) {
        NSDictionary *srv = self.servers[i];
        NSString *name = srv[@"server_name"] ?: [NSString stringWithFormat:@"Server %ld", (long)(i + 1)];
        
        UIButton *tabBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        tabBtn.tag = i;
        [tabBtn setTitle:name forState:UIControlStateNormal];
        tabBtn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        
        CGSize textSize = [name sizeWithAttributes:@{NSFontAttributeName: tabBtn.titleLabel.font}];
        CGFloat btnW = MAX(86, textSize.width + 28);
        tabBtn.frame = CGRectMake(xOffset, 2, btnW, 34);
        tabBtn.layer.cornerRadius = 8;
        
        if (i == self.currentServerIndex) {
            tabBtn.backgroundColor = [UIColor colorWithWhite:0.28 alpha:1.0];
            [tabBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        } else {
            tabBtn.backgroundColor = [UIColor clearColor];
            [tabBtn setTitleColor:[UIColor lightGrayColor] forState:UIControlStateNormal];
        }
        
        [tabBtn addTarget:self action:@selector(serverTabTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.serverScrollView addSubview:tabBtn];
        xOffset += btnW + 8;
    }
    self.serverScrollView.contentSize = CGSizeMake(xOffset, 38);
}
//Phần 3B: Lọc quảng cáo HLS (.m3u8) & Phát video
// =========================================================================
// [KHU VỰC 4]: LỌC QUẢNG CÁO HLS (.M3U8) & PHÁT VIDEO
// =========================================================================
- (NSArray<NSDictionary *> *)currentServerEpisodes {
    if (self.currentServerIndex >= 0 && self.currentServerIndex < self.servers.count) {
        return self.servers[self.currentServerIndex][@"server_data"] ?: @[];
    }
    return @[];
}

- (void)loadEpisodeAtIndex:(NSInteger)index {
    NSArray *eps = [self currentServerEpisodes];
    if (index < 0 || index >= eps.count) return;
    
    self.currentEpisodeIndex = index;
    NSDictionary *ep = eps[index];
    
    NSString *epName = ep[@"name"] ?: [NSString stringWithFormat:@"Tập %ld", (long)(index + 1)];
    if (![epName.lowercaseString containsString:@"tập"] && ![epName.lowercaseString containsString:@"full"]) {
        epName = [NSString stringWithFormat:@"Tập %@", epName];
    }
    NSString *srvName = self.servers[self.currentServerIndex][@"server_name"] ?: @"";
    NSString *baseTitle = self.movieTitle ?: @"Đang phát";
    self.titleLabel.text = srvName.length > 0 ? [NSString stringWithFormat:@"%@ — %@ (%@)", baseTitle, epName, srvName] : [NSString stringWithFormat:@"%@ — %@", baseTitle, epName];
    
    self.prevEpBtn.alpha = (index > 0) ? 1.0 : 0.4;
    self.nextEpBtn.alpha = (index < eps.count - 1) ? 1.0 : 0.4;
    
    [self.episodeCollectionView reloadData];
    
    NSString *urlStr = ep[@"link_m3u8"];
    if (urlStr.length == 0) urlStr = ep[@"link_embed"];
    if (urlStr.length > 0) {
        [self playStreamURL:urlStr];
    }
}

- (void)playStreamURL:(NSString *)urlString {
    // Tắt PiP cũ nếu người dùng mở tập/phim mới từ danh sách
    if (sActivePiPPlayer && sActivePiPPlayer != self) {
        [sActivePiPPlayer closePiPCompletely];
    }
    
    [self saveCurrentPlaybackProgress];
    [self.loadingSpinner startAnimating];
    [self.m3u8Task cancel];
    
    self.currentPlayingURL = urlString;
    self.saveTickCounter = 0;
    
    if ([urlString.lowercaseString containsString:@".m3u8"]) {
        NSURL *url = [NSURL URLWithString:urlString];
        __weak typeof(self) weakSelf = self;
        self.m3u8Task = [[NSURLSession sharedSession] dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (error || !data) {
                    [weakSelf startAVPlayerWithURL:url originalKey:urlString];
                    return;
                }
                NSString *m3u8Content = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
                NSURL *cleanURL = [weakSelf createAdFreeM3U8FromContent:m3u8Content baseURL:url];
                [weakSelf startAVPlayerWithURL:(cleanURL ?: url) originalKey:urlString];
            });
        }];
        [self.m3u8Task resume];
    } else {
        [self startAVPlayerWithURL:[NSURL URLWithString:urlString] originalKey:urlString];
    }
}

- (NSURL *)createAdFreeM3U8FromContent:(NSString *)content baseURL:(NSURL *)baseURL {
    if (content.length == 0 || [content containsString:@"#EXT-X-STREAM-INF"]) {
        return nil;
    }
    
    NSArray<NSString *> *lines = [content componentsSeparatedByCharactersInSet:[NSCharacterSet newlineCharacterSet]];
    NSMutableArray<NSString *> *cleanLines = [NSMutableArray arrayWithCapacity:lines.count];
    NSURL *folderURL = [baseURL URLByDeletingLastPathComponent];
    
    BOOL isAdBlock = NO;
    for (NSString *rawLine in lines) {
        NSString *line = [rawLine stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
        if (line.length == 0) continue;
        
        if ([line hasPrefix:@"#EXT-X-DISCONTINUITY"]) {
            isAdBlock = !isAdBlock;
            continue;
        }
        if (isAdBlock) continue;
        
        if (![line hasPrefix:@"#"] && ![line hasPrefix:@"http"]) {
            NSURL *absURL = [NSURL URLWithString:line relativeToURL:folderURL];
            if (absURL) line = absURL.absoluteString;
        }
        [cleanLines addObject:line];
    }
    
    NSString *finalM3U8 = [cleanLines componentsJoinedByString:@"\n"];
    NSString *tempPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"clean_stream.m3u8"];
    BOOL ok = [finalM3U8 writeToFile:tempPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
    return ok ? [NSURL fileURLWithPath:tempPath] : nil;
}

- (void)startAVPlayerWithURL:(NSURL *)playURL originalKey:(NSString *)originalKey {
    [[NSNotificationCenter defaultCenter] removeObserver:self name:AVPlayerItemDidPlayToEndTimeNotification object:nil];
    if (self.timeObserver && self.player) {
        [self.player removeTimeObserver:self.timeObserver];
        self.timeObserver = nil;
    }
    
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:playURL];
    if (!self.player) {
        self.player = [AVPlayer playerWithPlayerItem:item];
        self.playerLayer.player = self.player;
    } else {
        [self.player replaceCurrentItemWithPlayerItem:item];
    }
    
    double savedSeconds = [self savedProgressForURL:originalKey];
    if (savedSeconds > 5.0) {
        [self.player seekToTime:CMTimeMakeWithSeconds(savedSeconds, NSEC_PER_SEC)];
    }
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(playerDidFinishPlaying:)
                                                 name:AVPlayerItemDidPlayToEndTimeNotification
                                               object:item];
    
    __weak typeof(self) weakSelf = self;
    self.timeObserver = [self.player addPeriodicTimeObserverForInterval:CMTimeMakeWithSeconds(0.5, NSEC_PER_SEC)
                                                                  queue:dispatch_get_main_queue()
                                                             usingBlock:^(CMTime time) {
        [weakSelf updatePlaybackProgress];
    }];
    
    [self.player play];
    self.player.rate = self.currentRate;
    [self.playPauseBtn setTitle:@"❚❚" forState:UIControlStateNormal];
}

- (void)updatePlaybackProgress {
    if (!self.player || !self.player.currentItem) return;
    if (self.player.currentItem.status == AVPlayerItemStatusReadyToPlay) {
        [self.loadingSpinner stopAnimating];
    }
    if (self.isSeeking) return;
    
    double current = CMTimeGetSeconds(self.player.currentTime);
    double duration = CMTimeGetSeconds(self.player.currentItem.duration);
    
    if (isfinite(current) && current >= 0) {
        self.currentTimeLabel.text = [self formatTime:current];
        self.saveTickCounter++;
        if (self.saveTickCounter >= 10) {
            self.saveTickCounter = 0;
            [self saveCurrentPlaybackProgress];
        }
    }
    if (isfinite(duration) && duration > 0) {
        self.durationLabel.text = [self formatTime:duration];
        self.progressSlider.value = current / duration;
    }
}

- (void)playerDidFinishPlaying:(NSNotification *)note {
    [self clearSavedProgressForURL:self.currentPlayingURL];
    NSArray *eps = [self currentServerEpisodes];
    if (self.currentEpisodeIndex + 1 < eps.count) {
        [self loadEpisodeAtIndex:self.currentEpisodeIndex + 1];
    } else {
        [self.playPauseBtn setTitle:@"▶" forState:UIControlStateNormal];
    }
}
//Phần 4A-1: Cử chỉ chạm/kéo & Chế độ PiP nổi trên UIWindow
// =========================================================================
// [KHU VỰC 5]: SỰ KIỆN NÚT BẤM & CHẾ ĐỘ PiP NỔI TRÊN TOÀN ỨNG DỤNG
// =========================================================================
- (void)setupGestures {
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleScreenTap)];
    tap.cancelsTouchesInView = NO;
    [self.playerContainer addGestureRecognizer:tap];
    
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePiPPan:)];
    [self.playerContainer addGestureRecognizer:pan];
    
    // Nút X nhỏ góc phải trên của khung PiP để tắt hẳn PiP khi đang duyệt phim
    UIButton *pipCloseBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    pipCloseBtn.tag = 999;
    pipCloseBtn.frame = CGRectMake(240 - 36, 6, 30, 30);
    pipCloseBtn.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.8];
    pipCloseBtn.layer.cornerRadius = 15;
    [pipCloseBtn setTitle:@"✕" forState:UIControlStateNormal];
    [pipCloseBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    pipCloseBtn.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    pipCloseBtn.hidden = YES;
    [pipCloseBtn addTarget:self action:@selector(closePiPCompletely) forControlEvents:UIControlEventTouchUpInside];
    [self.playerContainer addSubview:pipCloseBtn];
}

- (void)togglePiPMode {
    UIWindow *mainWindow = [UIApplication sharedApplication].keyWindow;
    if (!mainWindow) return;
    
    UIButton *pipCloseBtn = (UIButton *)[self.playerContainer viewWithTag:999];
    
    if (!self.isPiPMode) {
        // BẬT PiP: Đưa khung video lên UIWindow và đóng màn hình PlayerViewController
        self.isPiPMode = YES;
        sActivePiPPlayer = self;
        
        if (self.drawerVisible) [self toggleDrawerTapped];
        self.controlsOverlay.hidden = YES;
        self.pipExpandBtn.hidden = NO;
        pipCloseBtn.hidden = NO;
        
        [self.playerContainer removeFromSuperview];
        self.playerContainer.autoresizingMask = UIViewAutoresizingNone;
        [mainWindow addSubview:self.playerContainer];
        
        CGFloat pipW = 240.0;
        CGFloat pipH = 135.0;
        CGRect pipFrame = CGRectMake(mainWindow.bounds.size.width - pipW - 16, mainWindow.bounds.size.height - pipH - 24, pipW, pipH);
        
        [UIView animateWithDuration:0.25 animations:^{
            self.playerContainer.frame = pipFrame;
            self.playerContainer.layer.cornerRadius = 12;
            self.playerContainer.layer.borderWidth = 1.5;
            self.playerContainer.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.35].CGColor;
            self.playerLayer.frame = self.playerContainer.bounds;
        }];
        
        [self dismissViewControllerAnimated:YES completion:nil];
        
    } else {
        // TẮT PiP (Phóng to lại): Mở lại PlayerViewController và đưa khung video về lại
        self.isPiPMode = NO;
        self.controlsOverlay.hidden = NO;
        self.pipExpandBtn.hidden = YES;
        pipCloseBtn.hidden = YES;
        
        UIViewController *topVC = mainWindow.rootViewController;
        while (topVC.presentedViewController) {
            topVC = topVC.presentedViewController;
        }
        
        [topVC presentViewController:self animated:YES completion:^{
            [self.playerContainer removeFromSuperview];
            self.playerContainer.frame = self.view.bounds;
            self.playerContainer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
            self.playerContainer.layer.cornerRadius = 0;
            self.playerContainer.layer.borderWidth = 0;
            self.playerLayer.frame = self.playerContainer.bounds;
            [self.view insertSubview:self.playerContainer atIndex:0];
            
            sActivePiPPlayer = nil;
            [self scheduleAutoHideControls];
        }];
    }
}

- (void)closePiPCompletely {
    [self saveCurrentPlaybackProgress];
    [self.player pause];
    [self.playerContainer removeFromSuperview];
    self.isPiPMode = NO;
    if (sActivePiPPlayer == self) {
        sActivePiPPlayer = nil;
    }
}

- (void)handlePiPPan:(UIPanGestureRecognizer *)pan {
    if (!self.isPiPMode || !self.playerContainer.superview) return;
    UIView *superV = self.playerContainer.superview;
    CGPoint translation = [pan translationInView:superV];
    CGPoint newCenter = CGPointMake(self.playerContainer.center.x + translation.x, self.playerContainer.center.y + translation.y);
    
    CGFloat halfW = self.playerContainer.bounds.size.width / 2.0;
    CGFloat halfH = self.playerContainer.bounds.size.height / 2.0;
    newCenter.x = MAX(halfW + 8, MIN(superV.bounds.size.width - halfW - 8, newCenter.x));
    newCenter.y = MAX(halfH + 20, MIN(superV.bounds.size.height - halfH - 8, newCenter.y));
    
    self.playerContainer.center = newCenter;
    [pan setTranslation:CGPointZero inView:superV];
}

- (void)handleScreenTap {
    if (self.isPiPMode) {
        [self playPauseTapped];
        return;
    }
    if (self.drawerVisible) {
        [self toggleDrawerTapped];
        return;
    }
    self.controlsVisible = !self.controlsVisible;
    [UIView animateWithDuration:0.2 animations:^{
        self.controlsOverlay.alpha = self.controlsVisible ? 1.0 : 0.0;
    }];
    if (self.controlsVisible) {
        [self scheduleAutoHideControls];
    }
}

//Phần 4A-2: Sự kiện bấm các nút điều khiển & Thanh trượt tua thời gian

- (void)scheduleAutoHideControls {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(autoHideControls) object:nil];
    [self performSelector:@selector(autoHideControls) withObject:nil afterDelay:4.5];
}

- (void)autoHideControls {
    if (self.drawerVisible || self.isSeeking || self.player.rate == 0 || self.isPiPMode) return;
    self.controlsVisible = NO;
    [UIView animateWithDuration:0.25 animations:^{
        self.controlsOverlay.alpha = 0.0;
    }];
}

- (void)closeTapped {
    [self saveCurrentPlaybackProgress];
    [self.player pause];
    if (sActivePiPPlayer == self) sActivePiPPlayer = nil;
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)playPauseTapped {
    if (self.player.rate > 0) {
        [self saveCurrentPlaybackProgress];
        [self.player pause];
        [self.playPauseBtn setTitle:@"▶" forState:UIControlStateNormal];
    } else {
        [self.player play];
        self.player.rate = self.currentRate;
        [self.playPauseBtn setTitle:@"❚❚" forState:UIControlStateNormal];
        [self scheduleAutoHideControls];
    }
}

- (void)rewindTapped {
    double current = CMTimeGetSeconds(self.player.currentTime);
    double target = MAX(0, current - 10.0);
    [self.player seekToTime:CMTimeMakeWithSeconds(target, NSEC_PER_SEC)];
    [self scheduleAutoHideControls];
}

- (void)forwardTapped {
    double current = CMTimeGetSeconds(self.player.currentTime);
    double duration = CMTimeGetSeconds(self.player.currentItem.duration);
    double target = isfinite(duration) ? MIN(duration, current + 10.0) : (current + 10.0);
    [self.player seekToTime:CMTimeMakeWithSeconds(target, NSEC_PER_SEC)];
    [self scheduleAutoHideControls];
}

- (void)prevEpisodeTapped {
    if (self.currentEpisodeIndex > 0) {
        [self loadEpisodeAtIndex:self.currentEpisodeIndex - 1];
    }
}

- (void)nextEpisodeTapped {
    NSArray *eps = [self currentServerEpisodes];
    if (self.currentEpisodeIndex + 1 < eps.count) {
        [self loadEpisodeAtIndex:self.currentEpisodeIndex + 1];
    }
}

- (void)speedTapped {
    if (self.currentRate == 1.0f) self.currentRate = 1.25f;
    else if (self.currentRate == 1.25f) self.currentRate = 1.5f;
    else if (self.currentRate == 1.5f) self.currentRate = 2.0f;
    else self.currentRate = 1.0f;
    
    [self.speedBtn setTitle:[NSString stringWithFormat:@"%.2gx", self.currentRate] forState:UIControlStateNormal];
    if (self.player.rate > 0) {
        self.player.rate = self.currentRate;
    }
    [self scheduleAutoHideControls];
}

- (void)toggleDrawerTapped {
    self.drawerVisible = !self.drawerVisible;
    self.drawerView.hidden = !self.drawerVisible;
    self.centerControlsView.hidden = self.drawerVisible;
    
    if (self.drawerVisible) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(autoHideControls) object:nil];
        self.controlsOverlay.alpha = 1.0;
        self.controlsVisible = YES;
        [self.toggleDrawerBtn setTitle:@"✕ Tập" forState:UIControlStateNormal];
        [self.episodeCollectionView reloadData];
    } else {
        [self.toggleDrawerBtn setTitle:@"≡ Tập" forState:UIControlStateNormal];
        [self scheduleAutoHideControls];
    }
}

- (void)serverTabTapped:(UIButton *)sender {
    if (sender.tag == self.currentServerIndex) return;
    self.currentServerIndex = sender.tag;
    [self rebuildServerTabs];
    
    NSArray *eps = [self currentServerEpisodes];
    NSInteger targetEp = MIN(self.currentEpisodeIndex, (NSInteger)eps.count - 1);
    [self loadEpisodeAtIndex:MAX(0, targetEp)];
}

- (void)sliderTouchDown {
    self.isSeeking = YES;
}

- (void)sliderValueChanged {
    double duration = CMTimeGetSeconds(self.player.currentItem.duration);
    if (isfinite(duration) && duration > 0) {
        self.currentTimeLabel.text = [self formatTime:self.progressSlider.value * duration];
    }
}

- (void)sliderTouchUp {
    double duration = CMTimeGetSeconds(self.player.currentItem.duration);
    if (isfinite(duration) && duration > 0) {
        double target = self.progressSlider.value * duration;
        [self.player seekToTime:CMTimeMakeWithSeconds(target, NSEC_PER_SEC) completionHandler:^(BOOL finished) {
            self.isSeeking = NO;
            [self saveCurrentPlaybackProgress];
            [self scheduleAutoHideControls];
        }];
    } else {
        self.isSeeking = NO;
    }
}

Phần 4B-1: Lưới tập 7 cột viên thuốc (UICollectionView)
// =========================================================================
// [KHU VỰC 6]: LƯỚI TẬP 7 CỘT VIÊN THUỐC
// =========================================================================
- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return [self currentServerEpisodes].count;
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat columns = 7.0;
    CGFloat totalPadding = 16.0 * 2 + 8.0 * (columns - 1);
    CGFloat itemW = floor((collectionView.bounds.size.width - totalPadding) / columns);
    return CGSizeMake(MAX(64, itemW), 36);
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    UICollectionViewCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"EpCell" forIndexPath:indexPath];
    
    UILabel *label = (UILabel *)[cell.contentView viewWithTag:101];
    if (!label) {
        cell.contentView.layer.cornerRadius = 18;
        cell.contentView.layer.masksToBounds = YES;
        
        label = [[UILabel alloc] initWithFrame:cell.contentView.bounds];
        label.tag = 101;
        label.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        label.textAlignment = NSTextAlignmentCenter;
        label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        [cell.contentView addSubview:label];
    }
    
    NSDictionary *ep = [self currentServerEpisodes][indexPath.item];
    NSString *rawName = ep[@"name"] ?: [NSString stringWithFormat:@"%ld", (long)(indexPath.item + 1)];
    if (![rawName.lowercaseString containsString:@"tập"] && ![rawName.lowercaseString containsString:@"full"]) {
        label.text = [NSString stringWithFormat:@"Tập %@", rawName];
    } else {
        label.text = rawName;
    }
    
    BOOL isActive = (indexPath.item == self.currentEpisodeIndex);
    if (isActive) {
        UIColor *activeGreen = [UIColor colorWithRed:0.18 green:0.80 blue:0.44 alpha:1.0];
        cell.contentView.backgroundColor = [UIColor colorWithRed:0.10 green:0.25 blue:0.17 alpha:0.9];
        cell.contentView.layer.borderWidth = 1.5;
        cell.contentView.layer.borderColor = activeGreen.CGColor;
        label.textColor = activeGreen;
    } else {
        cell.contentView.backgroundColor = [UIColor colorWithWhite:0.22 alpha:0.85];
        cell.contentView.layer.borderWidth = 0.0;
        label.textColor = [UIColor whiteColor];
    }
    
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    [self loadEpisodeAtIndex:indexPath.item];
}
Phần 4B-2: Lưu vị trí xem dở & Các hàm hỗ trợ cuối file
// =========================================================================
// [KHU VỰC 7]: LƯU VỊ TRÍ XEM DỞ & HÀM HỖ TRỢ
// =========================================================================
- (void)saveCurrentPlaybackProgress {
    if (self.currentPlayingURL.length == 0 || !self.player || !self.player.currentItem) return;
    double current = CMTimeGetSeconds(self.player.currentTime);
    double duration = CMTimeGetSeconds(self.player.currentItem.duration);
    if (!isfinite(current) || current < 5.0) return;
    
    if (isfinite(duration) && duration > 30.0 && (duration - current) < 15.0) {
        [self clearSavedProgressForURL:self.currentPlayingURL];
        return;
    }
    
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary *history = [[defaults dictionaryForKey:@"SavedPlaybackProgress"] mutableCopy] ?: [NSMutableDictionary dictionary];
    NSMutableArray *orderKeys = [[defaults arrayForKey:@"SavedPlaybackOrder"] mutableCopy] ?: [NSMutableArray array];
    
    history[self.currentPlayingURL] = @(current);
    [orderKeys removeObject:self.currentPlayingURL];
    [orderKeys addObject:self.currentPlayingURL];
    
    while (orderKeys.count > 50) {
        NSString *oldestKey = orderKeys.firstObject;
        [history removeObjectForKey:oldestKey];
        [orderKeys removeObjectAtIndex:0];
    }
    
    [defaults setObject:history forKey:@"SavedPlaybackProgress"];
    [defaults setObject:orderKeys forKey:@"SavedPlaybackOrder"];
}

- (double)savedProgressForURL:(NSString *)urlString {
    if (urlString.length == 0) return 0;
    NSDictionary *history = [[NSUserDefaults standardUserDefaults] dictionaryForKey:@"SavedPlaybackProgress"];
    return [history[urlString] doubleValue];
}

- (void)clearSavedProgressForURL:(NSString *)urlString {
    if (urlString.length == 0) return;
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSMutableDictionary *history = [[defaults dictionaryForKey:@"SavedPlaybackProgress"] mutableCopy];
    NSMutableArray *orderKeys = [[defaults arrayForKey:@"SavedPlaybackOrder"] mutableCopy];
    if (history && history[urlString]) {
        [history removeObjectForKey:urlString];
        [orderKeys removeObject:urlString];
        [defaults setObject:history forKey:@"SavedPlaybackProgress"];
        [defaults setObject:orderKeys forKey:@"SavedPlaybackOrder"];
    }
}

- (UIButton *)createCircleButtonWithFrame:(CGRect)frame title:(NSString *)title fontSize:(CGFloat)fontSize action:(SEL)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.frame = frame;
    btn.backgroundColor = [UIColor colorWithWhite:0.12 alpha:0.85];
    btn.layer.cornerRadius = frame.size.width / 2.0;
    btn.layer.borderWidth = 1.0;
    btn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.15].CGColor;
    [btn setTitle:title forState:UIControlStateNormal];
    [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont systemFontOfSize:fontSize weight:UIFontWeightBold];
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

- (UIImage *)circleImageWithSize:(CGSize)size color:(UIColor *)color {
    UIGraphicsBeginImageContextWithOptions(size, NO, 0.0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, color.CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(0, 0, size.width, size.height));
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (NSString *)formatTime:(double)seconds {
    NSInteger totalSeconds = (NSInteger)round(seconds);
    NSInteger mins = totalSeconds / 60;
    NSInteger secs = totalSeconds % 60;
    if (mins >= 60) {
        NSInteger hours = mins / 60;
        mins = mins % 60;
        return [NSString stringWithFormat:@"%02ld:%02ld:%02ld", (long)hours, (long)mins, (long)secs];
    }
    return [NSString stringWithFormat:@"%02ld:%02ld", (long)mins, (long)secs];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (!self.isPiPMode) {
        self.playerLayer.frame = self.playerContainer.bounds;
    }
}

@end

