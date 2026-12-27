#import "PlayerViewController.h"
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import "LocalHLSProxy.h"

#define UIColorFromRGB(rgbValue) [UIColor colorWithRed:((float)((rgbValue & 0xFF0000) >> 16))/255.0 \
                                                 green:((float)((rgbValue & 0xFF00) >> 8))/255.0 \
                                                  blue:((float)(rgbValue & 0xFF))/255.0 \
                                                 alpha:1.0]

static void *PlayerItemStatusContext = &PlayerItemStatusContext;

#pragma mark - Custom Cell Danh sách tập (6 cột viên thuốc)

@interface EpisodePillCell : UICollectionViewCell
@property (nonatomic, strong) UILabel *titleLabel;



@end

@implementation EpisodePillCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.contentView.layer.cornerRadius = frame.size.height / 2.0;
        self.contentView.layer.masksToBounds = YES;
        self.contentView.layer.borderWidth = 1.5;
        
        _titleLabel = [[UILabel alloc] initWithFrame:self.contentView.bounds];
        _titleLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        _titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        [self.contentView addSubview:_titleLabel];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.contentView.layer.cornerRadius = self.bounds.size.height / 2.0;
}

- (void)configureWithTitle:(NSString *)title isActive:(BOOL)isActive {
    self.titleLabel.text = title;
    if (isActive) {
        self.contentView.backgroundColor = [UIColor colorWithRed:0.28 green:0.04 blue:0.06 alpha:1.0];
        self.contentView.layer.borderColor = UIColorFromRGB(0xE50914).CGColor;
        self.titleLabel.textColor = UIColorFromRGB(0xE50914);
    } else {
        self.contentView.backgroundColor = UIColorFromRGB(0x252830);
        self.contentView.layer.borderColor = [UIColor clearColor].CGColor;
        self.titleLabel.textColor = [UIColor whiteColor];
    }
}

@end

#pragma mark - PlayerViewController Interface

@interface PlayerViewController () <UICollectionViewDelegate, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UIGestureRecognizerDelegate>

// Player Core
@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, strong) AVPlayerLayer *playerLayer;
@property (nonatomic, strong) AVPlayerItem *currentItem;
@property (nonatomic, strong) id timeObserver;
@property (nonatomic, assign) BOOL isObservingItem;

// Data State
@property (nonatomic, strong) NSArray<NSDictionary *> *currentEpisodes;
@property (nonatomic, assign) NSInteger currentEpisodeIndex;
@property (nonatomic, assign) float playbackRate;
@property (nonatomic, strong) NSTimer *sleepTimer;

@property (nonatomic, strong) NSTimer *hideControlsTimer;

@property (nonatomic, assign) NSInteger sleepMinutesRemaining;

// Main Views
@property (nonatomic, strong) UIView *playerContainerView;
@property (nonatomic, strong) UIActivityIndicatorView *loadingIndicator;
@property (nonatomic, strong) UIView *controlsOverlayView;

// Top Bar
@property (nonatomic, strong) UIView *topBarView;
@property (nonatomic, strong) UIButton *closeButton;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIView *rightPillContainer;
@property (nonatomic, strong) UIButton *pipButton;
@property (nonatomic, strong) UIButton *hideControlsButton;
@property (nonatomic, strong) UIButton *moreOptionsButton;
@property (nonatomic, strong) UIButton *centerPlayPauseButton;

// Floating Bottom Bar
@property (nonatomic, strong) UIView *bottomFloatingBar;
@property (nonatomic, strong) UILabel *currentTimeLabel;
@property (nonatomic, strong) UISlider *progressSlider;
@property (nonatomic, strong) UILabel *totalTimeLabel;
@property (nonatomic, strong) UIButton *episodeToggleButton;
@property (nonatomic, assign) BOOL isSliderDragging;
@property (nonatomic, strong) UIView *centerControlsBox;
@property (nonatomic, strong) UIButton *prevEpBtn;
@property (nonatomic, strong) UIButton *rewind10Btn;
@property (nonatomic, strong) UIButton *forward10Btn;
@property (nonatomic, strong) UIButton *nextEpBtn;

// Server & Episode Drawer
@property (nonatomic, strong) UIView *drawerContainerView;
@property (nonatomic, strong) UIView *serverPillWrapper;
@property (nonatomic, strong) UIScrollView *serverScrollView;
@property (nonatomic, strong) UICollectionView *episodeCollectionView;
@property (nonatomic, assign) BOOL isDrawerOpen;

// PiP Mode State
@property (nonatomic, assign) BOOL isPiPActive;
@property (nonatomic, strong) UIView *pipOverlayControls;
@property (nonatomic, strong) UIButton *pipExpandButton;
@property (nonatomic, strong) UIButton *pipCloseButton;
@property (nonatomic, strong) UIPanGestureRecognizer *pipPanGesture;
@property (nonatomic, strong) UITapGestureRecognizer *pipTapGesture;
@property (nonatomic, assign) CGRect originalFullFrame;

@end
@implementation PlayerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.playbackRate = 1.0f;
    [UIApplication sharedApplication].idleTimerDisabled = YES;
    
    [self setupPlayerView];
    [self setupControlsUI];
    [self setupDrawerUI];
    [self setupPiPControls];
    [self setupGestures];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(appDidEnterBackground)
                                                 name:UIApplicationDidEnterBackgroundNotification
                                               object:nil];

   

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(appWillEnterForeground)
                                                 name:UIApplicationWillEnterForegroundNotification
                                               object:nil];

  
    if (self.servers.count > 0) {
        [self reloadServersAndPlayInitial];
    }
[self resetAutoHideTimer];

}


- (void)dealloc {
    [UIApplication sharedApplication].idleTimerDisabled = NO;
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [self removeCurrentItemObservers];
    if (self.timeObserver && self.player) {
        [self.player removeTimeObserver:self.timeObserver];
        [self.hideControlsTimer invalidate];
        self.timeObserver = nil;
    }
    [self.sleepTimer invalidate];
    self.sleepTimer = nil;
    [self.player pause];
    self.player = nil;
}

- (BOOL)prefersStatusBarHidden {
    return !self.isPiPActive;
}

- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskLandscape;
}

- (void)loadNewPayload:(NSDictionary *)dict {
    if (!dict) return;
    if (self.isPiPActive) {
        [self expandFromPiP];
    }
    self.movieTitle = dict[@"movie"] ?: dict[@"movieTitle"] ?: @"Phim";
    self.servers = dict[@"servers"] ?: [NSArray array];
    self.currentEpisodeIndex = [dict[@"index"] integerValue];
    self.currentServerIndex = 0;
    
    NSString *curTitle = dict[@"curTitle"] ?: @"";
    for (NSInteger i = 0; i < self.servers.count; i++) {
        NSString *t = self.servers[i][@"title"] ?: self.servers[i][@"server_name"] ?: @"";
        if (curTitle.length > 0 && [t isEqualToString:curTitle]) {
            self.currentServerIndex = i;
            break;
        }
    }
    
    self.titleLabel.text = self.movieTitle;
    [self reloadServersAndPlayInitial];
[self resetAutoHideTimer];

}


#pragma mark - UI Setup

- (void)setupPlayerView {
    self.playerContainerView = [[UIView alloc] initWithFrame:self.view.bounds];
    self.playerContainerView.backgroundColor = [UIColor blackColor];
    self.playerContainerView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.playerContainerView];
    
    self.player = [[AVPlayer alloc] init];
    self.playerLayer = [AVPlayerLayer playerLayerWithPlayer:self.player];
    self.playerLayer.videoGravity = AVLayerVideoGravityResizeAspect;
    self.playerLayer.frame = self.playerContainerView.bounds;
    [self.playerContainerView.layer addSublayer:self.playerLayer];
    
    self.loadingIndicator = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleWhiteLarge];
    self.loadingIndicator.color = UIColorFromRGB(0xE50914);
    self.loadingIndicator.hidesWhenStopped = YES;
    [self.playerContainerView addSubview:self.loadingIndicator];
    
    __weak typeof(self) weakSelf = self;
    self.timeObserver = [self.player addPeriodicTimeObserverForInterval:CMTimeMakeWithSeconds(0.5, NSEC_PER_SEC)
                                                                 queue:dispatch_get_main_queue()
                                                            usingBlock:^(CMTime time) {
        [weakSelf updateProgressUI:time];
    }];
}

- (void)setupControlsUI {
    self.controlsOverlayView = [[UIView alloc] initWithFrame:self.view.bounds];
    self.controlsOverlayView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.25];
    self.controlsOverlayView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.controlsOverlayView];
    
    UIColor *subtleBorder = [UIColor colorWithWhite:1.0 alpha:0.16];
    
    // 1. TOP BAR
    self.topBarView = [[UIView alloc] init];
    [self.controlsOverlayView addSubview:self.topBarView];
    
    // Nút đóng X (38x38pt có viền mảnh)
    self.closeButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.closeButton.backgroundColor = UIColorFromRGB(0x1E2026);
    self.closeButton.layer.cornerRadius = 19.0;
    self.closeButton.layer.borderWidth = 1.0;
    self.closeButton.layer.borderColor = subtleBorder.CGColor;
    [self.closeButton addTarget:self action:@selector(handleCloseTapped) forControlEvents:UIControlEventTouchUpInside];
    [self applyVectorIconType:1 toButton:self.closeButton size:CGSizeMake(38, 38)];
    [self.topBarView addSubview:self.closeButton];
    
    // Tiêu đề phim rút gọn tự động
    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.text = self.movieTitle ?: @"";
    self.titleLabel.textColor = [UIColor whiteColor];
    self.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightBold];
    self.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.topBarView addSubview:self.titleLabel];
    
    // Khung viên thuốc bên phải (cornerRadius = 19, viền mảnh)
    self.rightPillContainer = [[UIView alloc] init];
    self.rightPillContainer.backgroundColor = UIColorFromRGB(0x1E2026);
    self.rightPillContainer.layer.cornerRadius = 19.0;
    self.rightPillContainer.layer.borderWidth = 1.0;
    self.rightPillContainer.layer.borderColor = subtleBorder.CGColor;
    [self.topBarView addSubview:self.rightPillContainer];
    
    self.pipButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.pipButton addTarget:self action:@selector(enterPiPMode) forControlEvents:UIControlEventTouchUpInside];
    [self applyVectorIconType:2 toButton:self.pipButton size:CGSizeMake(42, 38)];
    
    self.hideControlsButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.hideControlsButton addTarget:self action:@selector(hideControlsTapped) forControlEvents:UIControlEventTouchUpInside];
    [self applyVectorIconType:3 toButton:self.hideControlsButton size:CGSizeMake(42, 38)];
    
    self.moreOptionsButton = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.moreOptionsButton addTarget:self action:@selector(showMoreOptionsMenu) forControlEvents:UIControlEventTouchUpInside];
    [self applyVectorIconType:4 toButton:self.moreOptionsButton size:CGSizeMake(42, 38)];
    
    [self.rightPillContainer addSubview:self.pipButton];
    [self.rightPillContainer addSubview:self.hideControlsButton];
    [self.rightPillContainer addSubview:self.moreOptionsButton];
    
    // 2. FLOATING BOTTOM BAR (cornerRadius = 24, viền mảnh xám nhạt)
    self.bottomFloatingBar = [[UIView alloc] init];
    self.bottomFloatingBar.backgroundColor = UIColorFromRGB(0x16181D);
    self.bottomFloatingBar.layer.cornerRadius = 24.0;
    self.bottomFloatingBar.layer.borderWidth = 1.0;
    self.bottomFloatingBar.layer.borderColor = subtleBorder.CGColor;
    [self.controlsOverlayView addSubview:self.bottomFloatingBar];
    
           // Cụm 5 nút điều khiển ở giữa màn hình (Icon vector sắc nét)
    self.centerControlsBox = [[UIView alloc] init];
    [self.controlsOverlayView addSubview:self.centerControlsBox];

    self.prevEpBtn = [self buildCenterGlyphBtn:3 dim:40 badge:nil sel:@selector(handlePrevEpisode)];
    self.rewind10Btn = [self buildCenterGlyphBtn:5 dim:44 badge:@"10" sel:@selector(handleRewind10)];

    self.centerPlayPauseButton = [self buildCenterGlyphBtn:2 dim:56 badge:nil sel:@selector(togglePlayPause)];
    
    self.forward10Btn = [self buildCenterGlyphBtn:6 dim:44 badge:@"10" sel:@selector(handleForward10)];
    self.nextEpBtn = [self buildCenterGlyphBtn:4 dim:40 badge:nil sel:@selector(handleNextEpisode)];

    [self.centerControlsBox addSubview:self.prevEpBtn];
    [self.centerControlsBox addSubview:self.rewind10Btn];
    [self.centerControlsBox addSubview:self.centerPlayPauseButton];
    [self.centerControlsBox addSubview:self.forward10Btn];
    [self.centerControlsBox addSubview:self.nextEpBtn];

    self.currentTimeLabel = [[UILabel alloc] init];
    self.currentTimeLabel.text = @"00:00";
    self.currentTimeLabel.textColor = [UIColor whiteColor];
    self.currentTimeLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
    self.currentTimeLabel.textAlignment = NSTextAlignmentCenter;
    [self.bottomFloatingBar addSubview:self.currentTimeLabel];
    
    self.progressSlider = [[UISlider alloc] init];
    self.progressSlider.minimumTrackTintColor = UIColorFromRGB(0xE50914);
    self.progressSlider.maximumTrackTintColor = UIColorFromRGB(0x363A45);
    UIImage *thumbImg = [self createCircularThumbImageWithDiameter:16.0 color:[UIColor whiteColor]];
    [self.progressSlider setThumbImage:thumbImg forState:UIControlStateNormal];
    [self.progressSlider setThumbImage:thumbImg forState:UIControlStateHighlighted];
    [self.progressSlider addTarget:self action:@selector(sliderTouchDown) forControlEvents:UIControlEventTouchDown];
    [self.progressSlider addTarget:self action:@selector(sliderValueChanged) forControlEvents:UIControlEventValueChanged];
    [self.progressSlider addTarget:self action:@selector(sliderTouchUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [self.bottomFloatingBar addSubview:self.progressSlider];
    
    self.totalTimeLabel = [[UILabel alloc] init];
    self.totalTimeLabel.text = @"00:00";
    self.totalTimeLabel.textColor = [UIColor lightGrayColor];
    self.totalTimeLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
    self.totalTimeLabel.textAlignment = NSTextAlignmentCenter;
    [self.bottomFloatingBar addSubview:self.totalTimeLabel];
    
    self.episodeToggleButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.episodeToggleButton.backgroundColor = UIColorFromRGB(0x252830);
    self.episodeToggleButton.layer.cornerRadius = 16.0;
    [self.episodeToggleButton setTitle:@"≡ Tập" forState:UIControlStateNormal];
    [self.episodeToggleButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.episodeToggleButton.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    [self.episodeToggleButton addTarget:self action:@selector(toggleDrawer) forControlEvents:UIControlEventTouchUpInside];
    [self.bottomFloatingBar addSubview:self.episodeToggleButton];
}

// type: 1 = X, 2 = PiP, 3 = Chevron Down, 4 = Three Dots
- (void)applyVectorIconType:(NSInteger)type toButton:(UIButton *)btn size:(CGSize)size {
    CAShapeLayer *shape = [CAShapeLayer layer];
    shape.strokeColor = [UIColor whiteColor].CGColor;
    shape.fillColor = [UIColor clearColor].CGColor;
    shape.lineWidth = 1.6;
    shape.lineCap = kCALineCapRound;
    shape.lineJoin = kCALineJoinRound;
    
    UIBezierPath *path = [UIBezierPath bezierPath];
    CGFloat cx = size.width / 2.0;
    CGFloat cy = size.height / 2.0;
    
    if (type == 1) { // Nút X
        [path moveToPoint:CGPointMake(cx - 5.5, cy - 5.5)];
        [path addLineToPoint:CGPointMake(cx + 5.5, cy + 5.5)];
        [path moveToPoint:CGPointMake(cx + 5.5, cy - 5.5)];
        [path addLineToPoint:CGPointMake(cx - 5.5, cy + 5.5)];
    } else if (type == 2) { // Icon PiP (khung lớn + ô nhỏ góc dưới phải)
        [path appendPath:[UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx - 8, cy - 6, 16, 12) cornerRadius:2.0]];
        UIBezierPath *miniBox = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(cx, cy - 0.5, 6, 4.5) cornerRadius:1.0];
        [path appendPath:miniBox];
    } else if (type == 3) { // Mũi tên xuống (⌄)
        [path moveToPoint:CGPointMake(cx - 5.5, cy - 2.5)];
        [path addLineToPoint:CGPointMake(cx, cy + 3.0)];
        [path addLineToPoint:CGPointMake(cx + 5.5, cy - 2.5)];
    } else if (type == 4) { // Ba chấm ngang (•••)
        shape.fillColor = [UIColor whiteColor].CGColor;
        shape.strokeColor = [UIColor clearColor].CGColor;
        for (NSInteger i = -1; i <= 1; i++) {
            CGRect dotRect = CGRectMake(cx + (i * 5.5) - 1.5, cy - 1.5, 3.0, 3.0);
            [path appendPath:[UIBezierPath bezierPathWithOvalInRect:dotRect]];
        }
    }
    
    shape.path = path.CGPath;
    [btn.layer addSublayer:shape];
}

- (void)setupDrawerUI {
    self.drawerContainerView = [[UIView alloc] init];
    self.drawerContainerView.backgroundColor = UIColorFromRGB(0x121419);
    self.drawerContainerView.layer.cornerRadius = 18.0;
    self.drawerContainerView.layer.borderWidth = 1.0;
    self.drawerContainerView.layer.borderColor = UIColorFromRGB(0x262A34).CGColor;
    self.drawerContainerView.hidden = YES;
    [self.controlsOverlayView addSubview:self.drawerContainerView];
    
    self.serverPillWrapper = [[UIView alloc] init];
    self.serverPillWrapper.backgroundColor = UIColorFromRGB(0x1C1E24);
    self.serverPillWrapper.layer.cornerRadius = 20.0;
    [self.drawerContainerView addSubview:self.serverPillWrapper];
    
    self.serverScrollView = [[UIScrollView alloc] init];
    self.serverScrollView.showsHorizontalScrollIndicator = NO;
    [self.serverPillWrapper addSubview:self.serverScrollView];
    
    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.minimumInteritemSpacing = 8.0;
    layout.minimumLineSpacing = 10.0;
    layout.sectionInset = UIEdgeInsetsMake(4, 0, 8, 0);
    
    self.episodeCollectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    self.episodeCollectionView.backgroundColor = [UIColor clearColor];
    self.episodeCollectionView.delegate = self;
    self.episodeCollectionView.dataSource = self;
    [self.episodeCollectionView registerClass:[EpisodePillCell class] forCellWithReuseIdentifier:@"EpisodePillCell"];
    [self.drawerContainerView addSubview:self.episodeCollectionView];
}



- (UIImage *)createCircularThumbImageWithDiameter:(CGFloat)diameter color:(UIColor *)color {
    CGRect rect = CGRectMake(0, 0, diameter, diameter);
    UIGraphicsBeginImageContextWithOptions(rect.size, NO, 0.0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, color.CGColor);
    CGContextFillEllipseInRect(ctx, rect);
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    
    CGRect bounds = self.view.bounds;
    self.playerLayer.frame = self.playerContainerView.bounds;
    self.loadingIndicator.center = CGPointMake(CGRectGetMidX(self.playerContainerView.bounds), CGRectGetMidY(self.playerContainerView.bounds));
    
    if (self.isPiPActive) {
        self.pipOverlayControls.frame = bounds;
        self.pipCloseButton.frame = CGRectMake(6, 6, 26, 26);
        self.pipExpandButton.frame = CGRectMake(bounds.size.width - 32, 6, 26, 26);
        return;
    }
    
    CGFloat w = bounds.size.width;
    CGFloat h = bounds.size.height;
    
    // 1. Top Bar Layout
    self.topBarView.frame = CGRectMake(16, 12, w - 32, 38);
    self.closeButton.frame = CGRectMake(0, 0, 38, 38);
    
    CGFloat rightPillWidth = 126.0;
    self.rightPillContainer.frame = CGRectMake(self.topBarView.bounds.size.width - rightPillWidth, 0, rightPillWidth, 38);
    CGFloat btnW = rightPillWidth / 3.0;
    self.pipButton.frame = CGRectMake(0, 0, btnW, 38);
    self.hideControlsButton.frame = CGRectMake(btnW, 0, btnW, 38);
    self.moreOptionsButton.frame = CGRectMake(btnW * 2, 0, btnW, 38);
    
    CGFloat titleX = CGRectGetMaxX(self.closeButton.frame) + 12;
    CGFloat titleW = CGRectGetMinX(self.rightPillContainer.frame) - titleX - 12;
    self.titleLabel.frame = CGRectMake(titleX, 0, MAX(40, titleW), 38);
    
    // 2. Cụm 5 nút điều khiển ở giữa màn hình
    self.centerControlsBox.frame = CGRectMake((w - 300) / 2.0, (h - 56) / 2.0, 300, 56);
    self.prevEpBtn.frame = CGRectMake(0, 8, 40, 40);
    self.rewind10Btn.frame = CGRectMake(56, 6, 44, 44);
    self.centerPlayPauseButton.frame = CGRectMake(122, 0, 56, 56);
    self.forward10Btn.frame = CGRectMake(200, 6, 44, 44);
    self.nextEpBtn.frame = CGRectMake(260, 8, 40, 40);
    
    // 3. Floating Bottom Bar Layout
    CGFloat bottomBarH = 48.0;
    self.bottomFloatingBar.frame = CGRectMake(16, h - bottomBarH - 10, w - 32, bottomBarH);
    CGFloat barW = self.bottomFloatingBar.bounds.size.width;
    
    CGFloat epBtnW = 74.0;
    CGFloat epBtnH = 32.0;
    self.episodeToggleButton.frame = CGRectMake(barW - epBtnW - 8, (bottomBarH - epBtnH) / 2.0, epBtnW, epBtnH);
    
    CGFloat timeW = 54.0;
    self.currentTimeLabel.frame = CGRectMake(10, 0, timeW, bottomBarH);
    self.totalTimeLabel.frame = CGRectMake(CGRectGetMinX(self.episodeToggleButton.frame) - timeW - 6, 0, timeW, bottomBarH);
    
    CGFloat sliderX = CGRectGetMaxX(self.currentTimeLabel.frame) + 4;
    CGFloat sliderW = CGRectGetMinX(self.totalTimeLabel.frame) - sliderX - 4;
    self.progressSlider.frame = CGRectMake(sliderX, 0, MAX(40, sliderW), bottomBarH);
    
    // 4. Server & Episode Drawer Layout
    CGFloat drawerTop = CGRectGetMaxY(self.topBarView.frame) + 10;
    CGFloat drawerBottom = CGRectGetMinY(self.bottomFloatingBar.frame) - 10;
    CGFloat drawerH = MAX(140, drawerBottom - drawerTop);
    self.drawerContainerView.frame = CGRectMake(16, drawerTop, w - 32, drawerH);
    
    CGFloat dW = self.drawerContainerView.bounds.size.width;
    self.serverPillWrapper.frame = CGRectMake(14, 12, dW - 28, 40);
    self.serverScrollView.frame = self.serverPillWrapper.bounds;
    
    CGFloat colTop = CGRectGetMaxY(self.serverPillWrapper.frame) + 10;
    self.episodeCollectionView.frame = CGRectMake(14, colTop, dW - 28, drawerH - colTop - 8);
    [self.episodeCollectionView.collectionViewLayout invalidateLayout];
}


- (void)toggleDrawer {
    self.isDrawerOpen = !self.isDrawerOpen;
    self.drawerContainerView.hidden = !self.isDrawerOpen;
    self.centerControlsBox.hidden = self.isDrawerOpen;
    
    if (self.isDrawerOpen) {
        self.episodeToggleButton.backgroundColor = UIColorFromRGB(0xE50914);
        [self.episodeToggleButton setTitle:@"✕ Tập" forState:UIControlStateNormal];
        [self.episodeCollectionView reloadData];
    } else {
        self.episodeToggleButton.backgroundColor = UIColorFromRGB(0x252830);
        [self.episodeToggleButton setTitle:@"≡ Tập" forState:UIControlStateNormal];
    }
}



#pragma mark - Server & Episode Management

- (void)reloadServersAndPlayInitial {
    if (self.servers.count == 0) return;
    if (self.currentServerIndex >= self.servers.count) {
        self.currentServerIndex = 0;
    }
    [self buildServerTabs];
    [self selectServerAtIndex:self.currentServerIndex autoPlayEpisodeIndex:self.currentEpisodeIndex];
}

- (void)buildServerTabs {
    for (UIView *sub in self.serverScrollView.subviews) {
        [sub removeFromSuperview];
    }
    NSInteger count = self.servers.count;
    if (count == 0) return;
    
    CGFloat totalW = self.serverScrollView.bounds.size.width;
    if (totalW <= 0) totalW = self.view.bounds.size.width - 60;
    
    CGFloat padding = 4.0;
    CGFloat minTabW = 100.0;
    CGFloat tabW = (count * minTabW < totalW) ? ((totalW - padding * 2) / count) : minTabW;
    CGFloat tabH = 32.0;
    
    for (NSInteger i = 0; i < count; i++) {
        NSDictionary *srv = self.servers[i];
      NSString *srvName = srv[@"title"] ?: srv[@"server_name"] ?: [NSString stringWithFormat:@"Server %ld", (long)(i + 1)];

        
        UIButton *tabBtn = [UIButton buttonWithType:UIButtonTypeCustom];
        tabBtn.frame = CGRectMake(padding + i * tabW, padding, tabW, tabH);
        tabBtn.tag = 1000 + i;
        tabBtn.layer.cornerRadius = tabH / 2.0;
        [tabBtn setTitle:srvName forState:UIControlStateNormal];
        tabBtn.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
        [tabBtn addTarget:self action:@selector(serverTabTapped:) forControlEvents:UIControlEventTouchUpInside];
        
        if (i == self.currentServerIndex) {
            tabBtn.backgroundColor = UIColorFromRGB(0xE50914);
            [tabBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        } else {
            tabBtn.backgroundColor = [UIColor clearColor];
            [tabBtn setTitleColor:[UIColor lightGrayColor] forState:UIControlStateNormal];
        }
        [self.serverScrollView addSubview:tabBtn];
    }
    self.serverScrollView.contentSize = CGSizeMake(padding * 2 + count * tabW, 40);
}

- (void)serverTabTapped:(UIButton *)sender {
    NSInteger idx = sender.tag - 1000;
    if (idx == self.currentServerIndex) return;
    [self saveCurrentPlaybackProgress];
    [self selectServerAtIndex:idx autoPlayEpisodeIndex:self.currentEpisodeIndex];
}

- (void)selectServerAtIndex:(NSInteger)serverIdx autoPlayEpisodeIndex:(NSInteger)epIdx {
    if (serverIdx < 0 || serverIdx >= self.servers.count) return;
    
    self.currentServerIndex = serverIdx;
    [self buildServerTabs];
    
    NSDictionary *serverDict = self.servers[serverIdx];
   NSArray *eps = serverDict[@"episodes"] ?: serverDict[@"server_data"];
self.currentEpisodes = [eps isKindOfClass:[NSArray class]] ? eps : [NSArray array];


    if (self.currentEpisodes.count == 0) {
        [self.episodeCollectionView reloadData];
        return;
    }
    if (epIdx < 0 || epIdx >= self.currentEpisodes.count) {
        epIdx = 0;
    }
    self.currentEpisodeIndex = epIdx;
    [self.episodeCollectionView reloadData];
    [self playEpisodeAtIndex:epIdx];
}
#pragma mark - Direct Playback & KVO


- (void)playEpisodeAtIndex:(NSInteger)index {
    if (index < 0 || index >= self.currentEpisodes.count) return;
    self.currentEpisodeIndex = index;
    [self.episodeCollectionView reloadData];
   
    NSDictionary *epDict = self.currentEpisodes[index];
    NSString *epName = epDict[@"name"] ?: [NSString stringWithFormat:@"Tập %ld", (long)(index + 1)];
    self.titleLabel.text = [NSString stringWithFormat:@"%@ - %@", self.movieTitle ?: @"", epName];
    
    NSString *urlStr = epDict[@"url"];
    if (![urlStr isKindOfClass:[NSString class]] || urlStr.length == 0) {
        urlStr = epDict[@"link_m3u8"];
    }
    if (![urlStr isKindOfClass:[NSString class]] || urlStr.length == 0) {
        urlStr = epDict[@"link_embed"];
    }

    NSString *refOrigin = ([epDict[@"origin"] isKindOfClass:[NSString class]] && [epDict[@"origin"] length] > 0)
                          ? epDict[@"origin"]
                          : @"https://vsmov.com";

    NSURL *streamURL = [[LocalHLSProxy sharedProxy] proxiedURLFromOriginalM3U8:(urlStr ?: @"") referer:refOrigin];
    if (!streamURL) {
        [self fallbackToNextServer];
        return;
    }
    
    [self.loadingIndicator startAnimating];
    [self removeCurrentItemObservers];
    
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:streamURL options:nil];
    self.currentItem = [AVPlayerItem playerItemWithAsset:asset];
        if (@available(iOS 10.0, *)) {
        self.currentItem.preferredForwardBufferDuration = 5.0;
        self.currentItem.preferredPeakBitRate = 2500000;
    }

    
    [self.currentItem addObserver:self
                       forKeyPath:@"status"
                          options:NSKeyValueObservingOptionNew
                          context:PlayerItemStatusContext];
    self.isObservingItem = YES;
        [self.currentItem addObserver:self forKeyPath:@"playbackBufferEmpty" options:NSKeyValueObservingOptionNew context:PlayerItemStatusContext];
    [self.currentItem addObserver:self forKeyPath:@"playbackLikelyToKeepUp" options:NSKeyValueObservingOptionNew context:PlayerItemStatusContext];

   

    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(playerItemDidFinishPlaying:)
                                                 name:AVPlayerItemDidPlayToEndTimeNotification
                                               object:self.currentItem];
  
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(handlePlaybackStalled:)
                                                 name:AVPlayerItemPlaybackStalledNotification
                                               object:self.currentItem];

                                               
    
    [self.player replaceCurrentItemWithPlayerItem:self.currentItem];
    [self.player play];
    self.player.rate = self.playbackRate;
    [self.centerPlayPauseButton setImage:[self renderSharpGlyph:2 dim:56] forState:UIControlStateNormal];
}

- (void)removeCurrentItemObservers {
    if (self.currentItem) {
        [[NSNotificationCenter defaultCenter] removeObserver:self
                                                        name:AVPlayerItemDidPlayToEndTimeNotification
                                                      object:self.currentItem];
        [[NSNotificationCenter defaultCenter] removeObserver:self
                                                        name:AVPlayerItemPlaybackStalledNotification
                                                      object:self.currentItem];
        
        if (self.isObservingItem) {
            [self.currentItem removeObserver:self forKeyPath:@"status" context:PlayerItemStatusContext];
            [self.currentItem removeObserver:self forKeyPath:@"playbackBufferEmpty" context:PlayerItemStatusContext];
            [self.currentItem removeObserver:self forKeyPath:@"playbackLikelyToKeepUp" context:PlayerItemStatusContext];
            self.isObservingItem = NO;
        }
        self.currentItem = nil;
    }
}



- (void)observeValueForKeyPath:(NSString *)keyPath
                      ofObject:(id)object
                        change:(NSDictionary<NSKeyValueChangeKey,id> *)change
                       context:(void *)context {
    if (context == PlayerItemStatusContext) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if ([keyPath isEqualToString:@"status"]) {
                AVPlayerItemStatus status = [change[NSKeyValueChangeNewKey] integerValue];
                if (status == AVPlayerItemStatusReadyToPlay) {
                    [self.loadingIndicator stopAnimating];
                    [self restoreSavedPlaybackProgress];
                    [self.player play];
                    self.player.rate = self.playbackRate;
                } else if (status == AVPlayerItemStatusFailed) {
                    [self.loadingIndicator stopAnimating];
                    [self fallbackToNextServer];
                }
            } 
            else if ([keyPath isEqualToString:@"playbackBufferEmpty"]) {
                if ([change[NSKeyValueChangeNewKey] boolValue]) {
                    [self.loadingIndicator startAnimating];
                }
            } 
            else if ([keyPath isEqualToString:@"playbackLikelyToKeepUp"]) {
                if ([change[NSKeyValueChangeNewKey] boolValue]) {
                    [self.loadingIndicator stopAnimating];
                    if (self.player.rate == 0.0) {
                        [self.player play];
                        self.player.rate = self.playbackRate;
                    }
                }
            }
        });
    } else {
        [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
    }
}

- (void)handlePlaybackStalled:(NSNotification *)note {
    dispatch_async(dispatch_get_main_queue(), ^{
        [self.loadingIndicator startAnimating];
    });
}




- (void)fallbackToNextServer {
    if (self.servers.count <= 1) return;
    NSInteger nextServer = self.currentServerIndex + 1;
    if (nextServer < self.servers.count) {
        [self selectServerAtIndex:nextServer autoPlayEpisodeIndex:self.currentEpisodeIndex];
    }
}

- (void)playerItemDidFinishPlaying:(NSNotification *)note {
    [self clearSavedPlaybackProgress];
    if (self.currentEpisodeIndex + 1 < self.currentEpisodes.count) {
        [self playEpisodeAtIndex:self.currentEpisodeIndex + 1];
    } else {
    [self.centerPlayPauseButton setImage:[self renderSharpGlyph:1 dim:56] forState:UIControlStateNormal];

    }
    
    
}

#pragma mark - Progress Persistence & Slider

- (NSString *)progressStorageKey {
    NSDictionary *epDict = (self.currentEpisodeIndex < self.currentEpisodes.count) ? self.currentEpisodes[self.currentEpisodeIndex] : nil;
    NSString *epSlug = epDict[@"slug"] ?: epDict[@"name"] ?: [NSString stringWithFormat:@"%ld", (long)self.currentEpisodeIndex];
    return [NSString stringWithFormat:@"progress_%@_%@", self.movieTitle ?: @"movie", epSlug];
}

- (void)saveCurrentPlaybackProgress {
    if (!self.player || !self.currentItem) return;
    Float64 currentSec = CMTimeGetSeconds(self.player.currentTime);
    Float64 durationSec = CMTimeGetSeconds(self.currentItem.duration);
    if (isfinite(currentSec) && isfinite(durationSec) && durationSec > 10.0 && currentSec > 5.0 && currentSec < durationSec - 15.0) {
        [[NSUserDefaults standardUserDefaults] setDouble:currentSec forKey:[self progressStorageKey]];
        [[NSUserDefaults standardUserDefaults] synchronize];
    }
}

- (void)restoreSavedPlaybackProgress {
    double savedSec = [[NSUserDefaults standardUserDefaults] doubleForKey:[self progressStorageKey]];
    if (savedSec > 5.0 && self.currentItem) {
        Float64 durationSec = CMTimeGetSeconds(self.currentItem.duration);
        if (isfinite(durationSec) && savedSec < durationSec - 10.0) {
            [self.player seekToTime:CMTimeMakeWithSeconds(savedSec, NSEC_PER_SEC) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
        }
    }
}

- (void)clearSavedPlaybackProgress {
    [[NSUserDefaults standardUserDefaults] removeObjectForKey:[self progressStorageKey]];
}

- (void)appDidEnterBackground {
    [self saveCurrentPlaybackProgress];
    [self.player pause];
    self.playerLayer.player = nil;
}

- (void)appWillEnterForeground {
    [[AVAudioSession sharedInstance] setActive:YES error:nil];
    self.playerLayer.player = self.player;
    [[LocalHLSProxy sharedProxy] restartServer];
    if (self.currentEpisodes.count > 0 && self.currentEpisodeIndex >= 0) {
        [self playEpisodeAtIndex:self.currentEpisodeIndex];
    }
}


- (void)updateProgressUI:(CMTime)time {
    if (self.isSliderDragging || !self.currentItem) return;
    Float64 currentSec = CMTimeGetSeconds(time);
    Float64 durationSec = CMTimeGetSeconds(self.currentItem.duration);
    if (isfinite(currentSec) && isfinite(durationSec) && durationSec > 0) {
        self.progressSlider.value = (float)(currentSec / durationSec);
        self.currentTimeLabel.text = [self formatTimeSeconds:currentSec];
        self.totalTimeLabel.text = [self formatTimeSeconds:durationSec];
    }
}

- (NSString *)formatTimeSeconds:(Float64)seconds {
    if (!isfinite(seconds) || seconds < 0) return @"00:00";
    NSInteger total = (NSInteger)seconds;
    NSInteger hrs = total / 3600;
    NSInteger mins = (total % 3600) / 60;
    NSInteger secs = total % 60;
    if (hrs > 0) {
        return [NSString stringWithFormat:@"%02ld:%02ld:%02ld", (long)hrs, (long)mins, (long)secs];
    }
    return [NSString stringWithFormat:@"%02ld:%02ld", (long)mins, (long)secs];
}

- (void)sliderTouchDown {
    self.isSliderDragging = YES;
}

- (void)sliderValueChanged {
    if (!self.currentItem) return;
    Float64 durationSec = CMTimeGetSeconds(self.currentItem.duration);
    if (isfinite(durationSec) && durationSec > 0) {
        self.currentTimeLabel.text = [self formatTimeSeconds:self.progressSlider.value * durationSec];
    }
}


#pragma mark - Controls & Drawer Actions

- (void)togglePlayPause {
    if (self.player.rate > 0.0) {
        [self.player pause];
        [self saveCurrentPlaybackProgress];
        [self.centerPlayPauseButton setImage:[self renderSharpGlyph:1 dim:56] forState:UIControlStateNormal];
    } else {
        [self.player play];
        self.player.rate = self.playbackRate;
        [self.centerPlayPauseButton setImage:[self renderSharpGlyph:2 dim:56] forState:UIControlStateNormal];
    }
}


- (void)hideControlsTapped {
    self.controlsOverlayView.hidden = YES;
}
- (void)sliderTouchUp {
    if (!self.currentItem) {
        self.isSliderDragging = NO;
        return;
    }
    Float64 totalSec = CMTimeGetSeconds(self.currentItem.duration);
    if (isfinite(totalSec) && totalSec > 0) {
        CMTime target = CMTimeMakeWithSeconds(self.progressSlider.value * totalSec, NSEC_PER_SEC);
        __weak typeof(self) weakSelf = self;
        [self.player seekToTime:target toleranceBefore:kCMTimePositiveInfinity toleranceAfter:kCMTimePositiveInfinity completionHandler:^(BOOL finished) {
            dispatch_async(dispatch_get_main_queue(), ^{
                weakSelf.isSliderDragging = NO;
                [weakSelf.player play];
                weakSelf.player.rate = weakSelf.playbackRate;
            });
        }];
    } else {
        self.isSliderDragging = NO;
    }
}





- (void)handleCloseTapped {
    [self saveCurrentPlaybackProgress];
    [self.sleepTimer invalidate];
    [self.hideControlsTimer invalidate];
    self.sleepTimer = nil;

    if (self.timeObserver && self.player) {
        [self.player removeTimeObserver:self.timeObserver];
        self.timeObserver = nil;
    }

    [self.player pause];
    [self.currentItem cancelPendingSeeks];
    [self.currentItem.asset cancelLoading];
    [self removeCurrentItemObservers];
    [self.player replaceCurrentItemWithPlayerItem:nil];
    self.playerLayer.player = nil;
    self.player = nil;

    [[LocalHLSProxy sharedProxy] resetCacheForSeek];

    if (self.isPiPActive) {
        [self.view removeFromSuperview];
        [self removeFromParentViewController];
    } else if (self.presentingViewController) {
        [self dismissViewControllerAnimated:YES completion:nil];
    } else {
        [self.view removeFromSuperview];
        [self removeFromParentViewController];
    }
}


#pragma mark - More Options (Playback Speed & Sleep Timer)

- (void)showMoreOptionsMenu {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Tùy chọn phát"
                                                                   message:nil
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    
    NSArray *rates = @[@0.75, @1.0, @1.25, @1.5, @2.0];
    for (NSNumber *r in rates) {
        float val = [r floatValue];
        NSString *prefix = (fabsf(self.playbackRate - val) < 0.01f) ? @"✓ " : @"";
        NSString *title = [NSString stringWithFormat:@"%@Tốc độ %.2gx", prefix, val];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
            self.playbackRate = val;
            if (self.player.rate > 0.0) {
                self.player.rate = val;
            }
        }]];
    }
    
    NSArray *timerOptions = @[@15, @30, @60];
    for (NSNumber *mins in timerOptions) {
        NSInteger m = [mins integerValue];
        NSString *title = [NSString stringWithFormat:@"Hẹn giờ tắt: %ld phút", (long)m];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
            [self startSleepTimerWithMinutes:m];
        }]];
    }
    
    if (self.sleepTimer) {
        NSString *cancelTitle = [NSString stringWithFormat:@"Hủy hẹn giờ (còn %ld phút)", (long)self.sleepMinutesRemaining];
        [sheet addAction:[UIAlertAction actionWithTitle:cancelTitle style:UIAlertActionStyleDestructive handler:^(UIAlertAction * _Nonnull action) {
            [self.sleepTimer invalidate];
            self.sleepTimer = nil;
            self.sleepMinutesRemaining = 0;
        }]];
    }
    
    [sheet addAction:[UIAlertAction actionWithTitle:@"Đóng" style:UIAlertActionStyleCancel handler:nil]];
    
    UIPopoverPresentationController *popover = sheet.popoverPresentationController;
    if (popover) {
        popover.sourceView = self.moreOptionsButton;
        popover.sourceRect = self.moreOptionsButton.bounds;
        popover.permittedArrowDirections = UIPopoverArrowDirectionUp;
    }
    
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)startSleepTimerWithMinutes:(NSInteger)minutes {
    [self.sleepTimer invalidate];
    self.sleepMinutesRemaining = minutes;
    self.sleepTimer = [NSTimer scheduledTimerWithTimeInterval:60.0
                                                      target:self
                                                    selector:@selector(handleSleepTimerTick)
                                                    userInfo:nil
                                                     repeats:YES];
}

- (void)handleSleepTimerTick {
    self.sleepMinutesRemaining -= 1;
    if (self.sleepMinutesRemaining <= 0) {
        [self.sleepTimer invalidate];
        self.sleepTimer = nil;
        [self.player pause];
        [self saveCurrentPlaybackProgress];
       [self.centerPlayPauseButton setImage:[self renderSharpGlyph:1 dim:56] forState:UIControlStateNormal];

    }
}
#pragma mark - Floating PiP on UIWindow

- (void)setupPiPControls {
    self.pipOverlayControls = [[UIView alloc] initWithFrame:self.view.bounds];
    self.pipOverlayControls.backgroundColor = [UIColor clearColor];
    self.pipOverlayControls.hidden = YES;
    [self.view addSubview:self.pipOverlayControls];
    
    self.pipCloseButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.pipCloseButton.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.75];
    self.pipCloseButton.layer.cornerRadius = 13.0;
    [self.pipCloseButton setTitle:@"✕" forState:UIControlStateNormal];
    [self.pipCloseButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.pipCloseButton.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightBold];
    [self.pipCloseButton addTarget:self action:@selector(handleCloseTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.pipOverlayControls addSubview:self.pipCloseButton];
    
    self.pipExpandButton = [UIButton buttonWithType:UIButtonTypeCustom];
    self.pipExpandButton.backgroundColor = UIColorFromRGB(0xE50914);
    self.pipExpandButton.layer.cornerRadius = 13.0;
[self.pipExpandButton setTitle:@"\u2197" forState:UIControlStateNormal];
    [self.pipExpandButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.pipExpandButton.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    [self.pipExpandButton addTarget:self action:@selector(expandFromPiP) forControlEvents:UIControlEventTouchUpInside];
    [self.pipOverlayControls addSubview:self.pipExpandButton];
}

- (void)setupGestures {
    UITapGestureRecognizer *mainTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleMainScreenTap)];
    mainTap.cancelsTouchesInView = NO;
    mainTap.delegate = self;
    [self.view addGestureRecognizer:mainTap];

    UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(toggleVideoZoom)];
    doubleTap.numberOfTapsRequired = 2;
    doubleTap.cancelsTouchesInView = NO;
    doubleTap.delegate = self;
    [self.view addGestureRecognizer:doubleTap];
    [mainTap requireGestureRecognizerToFail:doubleTap];

    self.pipTapGesture = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(togglePlayPause)];
    self.pipTapGesture.cancelsTouchesInView = NO;
    self.pipTapGesture.enabled = NO;
    [self.pipOverlayControls addGestureRecognizer:self.pipTapGesture];

    self.pipPanGesture = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePiPPan:)];
    self.pipPanGesture.enabled = NO;
    [self.view addGestureRecognizer:self.pipPanGesture];
}


- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    if (self.isPiPActive) return YES;
    if ([touch.view isKindOfClass:[UIControl class]] ||
        [touch.view isDescendantOfView:self.bottomFloatingBar] ||
        [touch.view isDescendantOfView:self.topBarView] ||
        [touch.view isDescendantOfView:self.drawerContainerView]) {
        return NO;
    }
    return YES;
}

- (void)handleMainScreenTap {
    if (self.isPiPActive) return;
    self.controlsOverlayView.hidden = !self.controlsOverlayView.hidden;
     if (!self.controlsOverlayView.hidden) {
        [self resetAutoHideTimer];
    } else {
        [self.hideControlsTimer invalidate];
        self.hideControlsTimer = nil;
    }
}


- (void)resetAutoHideTimer {
    [self.hideControlsTimer invalidate];
    self.hideControlsTimer = nil;
    if (!self.controlsOverlayView.hidden && !self.isDrawerOpen) {
        self.hideControlsTimer = [NSTimer scheduledTimerWithTimeInterval:5.0 target:self selector:@selector(autoHideControls) userInfo:nil repeats:NO];
    }
}

- (void)autoHideControls {
    if (!self.isDrawerOpen && !self.isSliderDragging) {
        self.controlsOverlayView.hidden = YES;
    }
}


- (void)toggleVideoZoom {
    if (self.isPiPActive) return;
    BOOL isFilled = [self.playerLayer.videoGravity isEqualToString:AVLayerVideoGravityResizeAspectFill];
    self.playerLayer.videoGravity = isFilled ? AVLayerVideoGravityResizeAspect : AVLayerVideoGravityResizeAspectFill;
}


- (void)enterPiPMode {
    if (self.isPiPActive) return;
    UIWindow *keyWindow = [UIApplication sharedApplication].keyWindow;
    if (!keyWindow) return;
    
    self.isPiPActive = YES;
    self.originalFullFrame = keyWindow.bounds;
    
    if (self.presentingViewController) {
        [self dismissViewControllerAnimated:NO completion:^{
            [keyWindow addSubview:self.view];
            [self applyPiPWindowFrameOnWindow:keyWindow];
        }];
    } else {
        [keyWindow addSubview:self.view];
        [self applyPiPWindowFrameOnWindow:keyWindow];
    }
}

- (void)applyPiPWindowFrameOnWindow:(UIWindow *)window {
    CGFloat pipW = 192.0;
    CGFloat pipH = 108.0;
    CGRect targetFrame = CGRectMake(window.bounds.size.width - pipW - 14,
                                    window.bounds.size.height - pipH - 64,
                                    pipW,
                                    pipH);
    
    self.controlsOverlayView.hidden = YES;
    self.pipOverlayControls.hidden = NO;
    self.pipTapGesture.enabled = YES;
    self.pipPanGesture.enabled = YES;
    
    self.view.layer.cornerRadius = 12.0;
    self.view.layer.masksToBounds = YES;
    self.view.layer.borderWidth = 1.5;
    self.view.layer.borderColor = UIColorFromRGB(0xE50914).CGColor;
    
    [UIView animateWithDuration:0.25 animations:^{
        self.view.frame = targetFrame;
        [self.view layoutIfNeeded];
    }];
}

- (void)expandFromPiP {
    if (!self.isPiPActive) return;
    UIWindow *keyWindow = [UIApplication sharedApplication].keyWindow;
    if (!keyWindow) return;
    
    self.isPiPActive = NO;
    self.pipOverlayControls.hidden = YES;
    self.pipTapGesture.enabled = NO;
    self.pipPanGesture.enabled = NO;
    self.controlsOverlayView.hidden = NO;
    
    self.view.layer.cornerRadius = 0.0;
    self.view.layer.borderWidth = 0.0;
    
    [UIView animateWithDuration:0.25 animations:^{
        self.view.frame = keyWindow.bounds;
        [self.view layoutIfNeeded];
    }];
}

- (void)handlePiPPan:(UIPanGestureRecognizer *)pan {
    if (!self.isPiPActive || !self.view.superview) return;
    CGPoint translation = [pan translationInView:self.view.superview];
    CGPoint newCenter = CGPointMake(self.view.center.x + translation.x, self.view.center.y + translation.y);
    
    CGFloat halfW = self.view.bounds.size.width / 2.0;
    CGFloat halfH = self.view.bounds.size.height / 2.0;
    CGSize parentSize = self.view.superview.bounds.size;
    
    newCenter.x = MAX(halfW + 8, MIN(parentSize.width - halfW - 8, newCenter.x));
    newCenter.y = MAX(halfH + 20, MIN(parentSize.height - halfH - 20, newCenter.y));
    
    self.view.center = newCenter;
    [pan setTranslation:CGPointZero inView:self.view.superview];
}

#pragma mark - UICollectionView DataSource & Layout (6 Cột)

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return self.currentEpisodes.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    EpisodePillCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"EpisodePillCell" forIndexPath:indexPath];
    NSDictionary *ep = self.currentEpisodes[indexPath.item];
    NSString *rawName = ep[@"name"] ?: [NSString stringWithFormat:@"%ld", (long)(indexPath.item + 1)];
    NSString *displayTitle = [rawName hasPrefix:@"Tập"] ? rawName : [NSString stringWithFormat:@"Tập %@", rawName];
    
    [cell configureWithTitle:displayTitle isActive:(indexPath.item == self.currentEpisodeIndex)];
    return cell;
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)collectionViewLayout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat totalW = collectionView.bounds.size.width;
    CGFloat spacing = 8.0;
    CGFloat columns = 6.0;
    CGFloat itemW = floorf((totalW - spacing * (columns - 1)) / columns);
    return CGSizeMake(MAX(40.0, itemW), 34.0);
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.item == self.currentEpisodeIndex) return;
    [self saveCurrentPlaybackProgress];
    [self playEpisodeAtIndex:indexPath.item];
}
#pragma mark - Vẽ Icon & Xử lý Cụm 5 Nút Trung Tâm

- (UIImage *)renderSharpGlyph:(NSInteger)kind dim:(CGFloat)dim {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(dim, dim), NO, 0.0);
    CGContextRef g = UIGraphicsGetCurrentContext();
    [[UIColor whiteColor] setFill];
    [[UIColor whiteColor] setStroke];
    CGContextSetLineWidth(g, 2.0);
    CGContextSetLineCap(g, kCGLineCapRound);
    CGFloat lo = dim * 0.28, hi = dim - lo, mid = dim * 0.5;
    if (kind == 1) { // Play
        CGContextMoveToPoint(g, lo + 2.0, lo); CGContextAddLineToPoint(g, hi, mid); CGContextAddLineToPoint(g, lo + 2.0, hi);
        CGContextClosePath(g); CGContextFillPath(g);
    } else if (kind == 2) { // Pause
        CGFloat barW = dim * 0.11;
        CGContextFillRect(g, CGRectMake(mid - barW - 2.5, lo, barW, hi - lo));
        CGContextFillRect(g, CGRectMake(mid + 2.5, lo, barW, hi - lo));
    } else if (kind == 3 || kind == 4) { // Prev / Next
        BOOL next = (kind == 4);
        CGContextFillRect(g, CGRectMake(next ? hi - 2.4 : lo, lo + 2.0, 2.4, hi - lo - 4.0));
        CGContextMoveToPoint(g, next ? lo : hi, lo + 2.0);
        CGContextAddLineToPoint(g, next ? hi - 4.0 : lo + 4.0, mid);
        CGContextAddLineToPoint(g, next ? lo : hi, hi - 2.0);
        CGContextClosePath(g); CGContextFillPath(g);
    } else { // Arc -10 / +10
        BOOL fwd = (kind == 6);
        CGContextAddArc(g, mid, mid, dim * 0.27, -M_PI_2, fwd ? M_PI * 1.15 : -M_PI * 2.15, !fwd);
        CGContextStrokePath(g);
    }
    UIImage *out = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return out;
}

- (UIButton *)buildCenterGlyphBtn:(NSInteger)kind dim:(CGFloat)dim badge:(NSString *)badge sel:(SEL)sel {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeCustom];
    btn.frame = CGRectMake(0, 0, dim, dim);
    btn.layer.cornerRadius = dim * 0.5;
    btn.backgroundColor = [UIColor colorWithWhite:0.06 alpha:0.75];
    [btn setImage:[self renderSharpGlyph:kind dim:dim] forState:UIControlStateNormal];
    if (badge.length > 0) {
        UILabel *num = [[UILabel alloc] initWithFrame:btn.bounds];
        num.text = badge;
        num.textColor = [UIColor whiteColor];
        num.font = [UIFont boldSystemFontOfSize:9.5];
        num.textAlignment = NSTextAlignmentCenter;
        [btn addSubview:num];
    }
    [btn addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

- (void)handlePrevEpisode {
    if (self.currentEpisodes.count == 0) return;
    NSInteger prevIndex = self.currentEpisodeIndex - 1;
    if (prevIndex < 0) return;
    [self saveCurrentPlaybackProgress];
    [self playEpisodeAtIndex:prevIndex];
}

- (void)handleNextEpisode {
    if (self.currentEpisodes.count == 0) return;
    NSInteger nextIndex = self.currentEpisodeIndex + 1;
    if (nextIndex >= self.currentEpisodes.count) return;
    [self saveCurrentPlaybackProgress];
    [self playEpisodeAtIndex:nextIndex];
}

- (void)handleRewind10 {
    if (!self.player || !self.player.currentItem) return;
    CMTime currentTime = self.player.currentTime;
    if (CMTIME_IS_INVALID(currentTime)) return;
    Float64 currentSeconds = CMTimeGetSeconds(currentTime);
    if (!isfinite(currentSeconds)) return;
    Float64 targetSeconds = MAX(0.0, currentSeconds - 10.0);
    [self.player seekToTime:CMTimeMakeWithSeconds(targetSeconds, NSEC_PER_SEC) toleranceBefore:kCMTimePositiveInfinity toleranceAfter:kCMTimeZero];
}

- (void)handleForward10 {
    if (!self.player || !self.player.currentItem) return;
    CMTime currentTime = self.player.currentTime;
    CMTime duration = self.player.currentItem.duration;
    if (CMTIME_IS_INVALID(currentTime) || CMTIME_IS_INVALID(duration) || CMTIME_IS_INDEFINITE(duration)) return;
    Float64 currentSeconds = CMTimeGetSeconds(currentTime);
    Float64 totalSeconds = CMTimeGetSeconds(duration);
    if (!isfinite(currentSeconds) || !isfinite(totalSeconds) || totalSeconds <= 1.0) return;
    Float64 targetSeconds = MIN(totalSeconds - 0.5, currentSeconds + 10.0);
    if (targetSeconds > currentSeconds) {
        [self.player seekToTime:CMTimeMakeWithSeconds(targetSeconds, NSEC_PER_SEC) toleranceBefore:kCMTimePositiveInfinity toleranceAfter:kCMTimeZero];
    }
}

@end
