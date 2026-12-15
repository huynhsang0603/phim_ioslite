#import "PlayerViewController.h"
#import <AVFoundation/AVFoundation.h>
#import <AVKit/AVKit.h>

#define RED_ACCENT [UIColor colorWithRed:0.90 green:0.04 blue:0.08 alpha:1.0]

static PlayerViewController *activePipPlayerVC = nil;

@interface PlayerViewController () <AVPictureInPictureControllerDelegate, UICollectionViewDataSource, UICollectionViewDelegate>

@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, strong) AVPlayerLayer *playerLayer;
@property (nonatomic, strong) AVPictureInPictureController *pipController;
@property (nonatomic, strong) id timeObserver;

// Nhận dữ liệu động từ loadNewPayload:(NSDictionary *)dict

@property (nonatomic, strong) NSArray<NSDictionary *> *streams;
@property (nonatomic, strong) NSArray<NSDictionary *> *currentEpisodes;
@property (nonatomic, assign) NSInteger currentStreamIndex;
@property (nonatomic, assign) NSInteger currentEpisodeIndex;

@property (nonatomic, strong) UIView *overlayView;
@property (nonatomic, strong) UIView *drawerView;
@property (nonatomic, strong) UIButton *closeBtn;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *hlsBadge;
@property (nonatomic, strong) UIScrollView *streamScroll;
@property (nonatomic, strong) UICollectionView *episodeCollectionView;

@property (nonatomic, strong) UIView *centerControlsView;
@property (nonatomic, strong) UIButton *playPauseButton;
@property (nonatomic, strong) UISlider *progressSlider;
@property (nonatomic, strong) UILabel *currentTimeLabel;
@property (nonatomic, strong) UILabel *durationLabel;
@property (nonatomic, strong) UIButton *toggleDrawerButton;

@property (nonatomic, strong) NSTimer *hideControlsTimer;

@end

@implementation PlayerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    
    if (activePipPlayerVC && activePipPlayerVC != self) {
        [activePipPlayerVC forceStopAndClean];
    }
    
    [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:nil];
    [[AVAudioSession sharedInstance] setActive:YES error:nil];
    
    [self setupPlayer];
    [self setupUI];
    [self rebuildStreamTabs];
    [self reloadStreamData];
    [self loadEpisodeAtIndex:self.currentEpisodeIndex];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    if (w <= 0 || h <= 0) return;
    
    self.playerLayer.frame = self.view.bounds;
    self.overlayView.frame = self.view.bounds;
    
    self.closeBtn.frame = CGRectMake(16, 16, 38, 38);
    self.hlsBadge.frame = CGRectMake(w - 145, 19, 130, 32);
    self.titleLabel.frame = CGRectMake(64, 16, w - 220, 38);
    
    self.centerControlsView.frame = CGRectMake((w - 380)/2.0, (h - 70)/2.0, 380, 70);
    self.drawerView.frame = CGRectMake(15, 62, w - 30, 275);
    self.streamScroll.frame = CGRectMake(10, 8, self.drawerView.bounds.size.width - 20, 38);
    self.episodeCollectionView.frame = CGRectMake(10, 52, self.drawerView.bounds.size.width - 20, 212);
    
    self.currentTimeLabel.frame = CGRectMake(20, h - 45, 55, 25);
    self.progressSlider.frame = CGRectMake(80, h - 45, w - 235, 25);
    self.durationLabel.frame = CGRectMake(w - 150, h - 45, 55, 25);
    self.toggleDrawerButton.frame = CGRectMake(w - 90, h - 48, 72, 30);
}

- (void)setupPlayer {
    self.player = [[AVPlayer alloc] init];
    self.playerLayer = [AVPlayerLayer playerLayerWithPlayer:self.player];
    self.playerLayer.videoGravity = AVLayerVideoGravityResizeAspect;
    [self.view.layer addSublayer:self.playerLayer];
    
    if ([AVPictureInPictureController isPictureInPictureSupported]) {
        self.pipController = [[AVPictureInPictureController alloc] initWithPlayerLayer:self.playerLayer];
        self.pipController.delegate = self;
    }
    
    __weak typeof(self) weakSelf = self;
    self.timeObserver = [self.player addPeriodicTimeObserverForInterval:CMTimeMake(1, 1) queue:dispatch_get_main_queue() usingBlock:^(CMTime time) {
        [weakSelf updateProgressUI];
    }];
}

- (UIButton *)circleBtn:(NSString *)title size:(CGFloat)size font:(CGFloat)fSize action:(SEL)action {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.frame = CGRectMake(0, 0, size, size);
    [btn setTitle:title forState:UIControlStateNormal];
    [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:fSize];
    btn.backgroundColor = [UIColor colorWithWhite:0.12 alpha:0.85];
    btn.layer.cornerRadius = size / 2.0;
    btn.layer.borderWidth = 1.0;
    btn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.2].CGColor;
    [btn addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

- (void)setupUI {
    self.overlayView = [[UIView alloc] initWithFrame:self.view.bounds];
    self.overlayView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.3];
    [self.view addSubview:self.overlayView];
    
    self.closeBtn = [self circleBtn:@"✕" size:38 font:17 action:@selector(closePlayer)];
    [self.overlayView addSubview:self.closeBtn];
    
    self.titleLabel = [[UILabel alloc] init];
    self.titleLabel.textColor = [UIColor whiteColor];
    self.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    [self.overlayView addSubview:self.titleLabel];
   
    
    self.centerControlsView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 380, 70)];
    [self.overlayView addSubview:self.centerControlsView];
    
    UIButton *prevBtn = [self circleBtn:@"⏮" size:46 font:16 action:@selector(prevEpisode)];
    prevBtn.center = CGPointMake(35, 35);
    [self.centerControlsView addSubview:prevBtn];
    
    UIButton *back10 = [self circleBtn:@"↺10" size:52 font:13 action:@selector(seekBackward10)];
    back10.center = CGPointMake(108, 35);
    [self.centerControlsView addSubview:back10];
    
    self.playPauseButton = [self circleBtn:@"❚❚" size:68 font:24 action:@selector(togglePlayPause)];
    self.playPauseButton.center = CGPointMake(190, 35);
    [self.centerControlsView addSubview:self.playPauseButton];
    
    UIButton *fwd10 = [self circleBtn:@"10↻" size:52 font:13 action:@selector(seekForward10)];
    fwd10.center = CGPointMake(272, 35);
    [self.centerControlsView addSubview:fwd10];
    
    UIButton *nextBtn = [self circleBtn:@"⏭" size:46 font:16 action:@selector(nextEpisode)];
    nextBtn.center = CGPointMake(345, 35);
    [self.centerControlsView addSubview:nextBtn];
    self.drawerView = [[UIView alloc] init];
    self.drawerView.backgroundColor = [UIColor colorWithWhite:0.06 alpha:0.96];
    self.drawerView.layer.cornerRadius = 12;
    self.drawerView.hidden = YES;
    [self.overlayView addSubview:self.drawerView];
    
    self.streamScroll = [[UIScrollView alloc] init];
    self.streamScroll.showsHorizontalScrollIndicator = NO;
    [self.drawerView addSubview:self.streamScroll];
    
    CGFloat xOffset = 6;
    NSArray *safeStreams = [self.streams isKindOfClass:[NSArray class]] ? self.streams : @[];
    
        UIButton *tabBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        tabBtn.tag = 1000 + i;
        [tabBtn setTitle:name forState:UIControlStateNormal];
        tabBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
        
        CGFloat btnW = [name sizeWithAttributes:@{NSFontAttributeName: tabBtn.titleLabel.font}].width + 24;
        tabBtn.frame = CGRectMake(xOffset, 3, btnW, 30);
        tabBtn.layer.cornerRadius = 15;
        tabBtn.backgroundColor = (i == self.currentStreamIndex) ? [UIColor colorWithWhite:0.25 alpha:0.9] : [UIColor clearColor];
        [tabBtn setTitleColor:(i == self.currentStreamIndex ? [UIColor whiteColor] : [UIColor lightGrayColor]) forState:UIControlStateNormal];
        
        [tabBtn addTarget:self action:@selector(streamTabTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.streamScroll addSubview:tabBtn];
        xOffset += btnW + 8;
    }
    self.streamScroll.contentSize = CGSizeMake(xOffset, 38);
    
    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    CGFloat w = MAX(320, self.view.bounds.size.width);
    layout.itemSize = CGSizeMake((w - 50 - 48) / 7.0, 36);
    layout.minimumInteritemSpacing = 8;
    layout.minimumLineSpacing = 8;
    
    self.episodeCollectionView = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    self.episodeCollectionView.backgroundColor = [UIColor clearColor];
    self.episodeCollectionView.dataSource = self;
    self.episodeCollectionView.delegate = self;
    [self.episodeCollectionView registerClass:[UICollectionViewCell class] forCellWithReuseIdentifier:@"EpCell"];
    [self.drawerView addSubview:self.episodeCollectionView];
    
    self.currentTimeLabel = [[UILabel alloc] init];
    self.currentTimeLabel.text = @"00:00";
    self.currentTimeLabel.textColor = [UIColor whiteColor];
    self.currentTimeLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
    [self.overlayView addSubview:self.currentTimeLabel];
    
    self.progressSlider = [[UISlider alloc] init];
    self.progressSlider.minimumTrackTintColor = RED_ACCENT;
    self.progressSlider.maximumTrackTintColor = [UIColor darkGrayColor];
    [self.progressSlider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    [self.overlayView addSubview:self.progressSlider];
    
    self.durationLabel = [[UILabel alloc] init];
    self.durationLabel.text = @"00:00";
    self.durationLabel.textColor = [UIColor whiteColor];
    self.durationLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
    [self.overlayView addSubview:self.durationLabel];
    
    self.toggleDrawerButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.toggleDrawerButton setTitle:@"≡ Tập" forState:UIControlStateNormal];
    [self.toggleDrawerButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.toggleDrawerButton.titleLabel.font = [UIFont boldSystemFontOfSize:15];
    [self.toggleDrawerButton addTarget:self action:@selector(toggleDrawer) forControlEvents:UIControlEventTouchUpInside];
    [self.overlayView addSubview:self.toggleDrawerButton];
    
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleScreenTap:)];
    tap.cancelsTouchesInView = NO;
    [self.view addGestureRecognizer:tap];
    [self resetHideTimer];
}

#pragma mark - Hàm tương thích PlayerViewController.h

- (void)loadNewPayload:(NSDictionary *)dict {
    if (![dict isKindOfClass:[NSDictionary class]]) return;
    
    // Đọc động mọi key tên phim, danh sách luồng và vị trí tập từ payload
    self.movieTitle = dict[@"movieTitle"] ?: dict[@"title"] ?: dict[@"name"] ?: @"Đang phát";
    
    NSArray *rawStreams = dict[@"streams"] ?: dict[@"episodes"] ?: dict[@"servers"];
    self.streams = [rawStreams isKindOfClass:[NSArray class]] ? rawStreams : @[];
    
    self.currentStreamIndex = [dict[@"streamIndex"] ?: dict[@"serverIndex"] ?: @0 integerValue];
    self.currentEpisodeIndex = [dict[@"episodeIndex"] ?: dict[@"index"] ?: @0 integerValue];
    
    if (self.isViewLoaded) {
        [self rebuildStreamTabs];
        [self reloadStreamData];
        [self loadEpisodeAtIndex:self.currentEpisodeIndex];
    }
}

- (void)expandFromPiP {
    if (self.pipController.isPictureInPictureActive) {
        [self.pipController stopPictureInPicture];
    }
}

- (void)rebuildStreamTabs {
    for (UIView *sub in self.streamScroll.subviews) [sub removeFromSuperview];
    
    CGFloat xOffset = 6;
    for (NSInteger i = 0; i < self.streams.count; i++) {
        NSDictionary *item = self.streams[i];
        if (![item isKindOfClass:[NSDictionary class]]) continue;
        NSString *name = item[@"server_name"] ?: item[@"name"] ?: item[@"title"] ?: @"Luồng phát";
        
        UIButton *tabBtn = [UIButton buttonWithType:UIButtonTypeSystem];
        tabBtn.tag = 1000 + i;
        [tabBtn setTitle:name forState:UIControlStateNormal];
        tabBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
        
        CGFloat btnW = [name sizeWithAttributes:@{NSFontAttributeName: tabBtn.titleLabel.font}].width + 24;
        tabBtn.frame = CGRectMake(xOffset, 3, btnW, 30);
        tabBtn.layer.cornerRadius = 15;
        tabBtn.backgroundColor = (i == self.currentStreamIndex) ? [UIColor colorWithWhite:0.25 alpha:0.9] : [UIColor clearColor];
        [tabBtn setTitleColor:(i == self.currentStreamIndex ? [UIColor whiteColor] : [UIColor lightGrayColor]) forState:UIControlStateNormal];
        
        [tabBtn addTarget:self action:@selector(streamTabTapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.streamScroll addSubview:tabBtn];
        xOffset += btnW + 8;
    }
    self.streamScroll.contentSize = CGSizeMake(xOffset, 38);
}

- (void)reloadStreamData {
    if ([self.streams isKindOfClass:[NSArray class]] && self.currentStreamIndex < self.streams.count) {
        NSDictionary *srv = self.streams[self.currentStreamIndex];
        NSArray *eps = srv[@"server_data"] ?: srv[@"episodes"] ?: srv[@"items"];
        self.currentEpisodes = [eps isKindOfClass:[NSArray class]] ? eps : @[];
    } else {
        self.currentEpisodes = @[];
    }
    [self.episodeCollectionView reloadData];
}

- (void)streamTabTapped:(UIButton *)sender {
    self.currentStreamIndex = sender.tag - 1000;
    for (UIView *sub in sender.superview.subviews) {
        if ([sub isKindOfClass:[UIButton class]]) {
            UIButton *btn = (UIButton *)sub;
            BOOL sel = (btn.tag == sender.tag);
            btn.backgroundColor = sel ? [UIColor colorWithWhite:0.25 alpha:0.9] : [UIColor clearColor];
            [btn setTitleColor:(sel ? [UIColor whiteColor] : [UIColor lightGrayColor]) forState:UIControlStateNormal];
        }
    }
    [self reloadStreamData];
    [self loadEpisodeAtIndex:(self.currentEpisodeIndex < self.currentEpisodes.count) ? self.currentEpisodeIndex : 0];
}

- (void)loadEpisodeAtIndex:(NSInteger)index {
    if (index < 0 || index >= self.currentEpisodes.count) return;
    self.currentEpisodeIndex = index;
    
    NSDictionary *ep = self.currentEpisodes[index];
    if (![ep isKindOfClass:[NSDictionary class]]) return;
    
    NSString *urlStr = ep[@"link_m3u8"] ?: ep[@"url"] ?: ep[@"link"];
    if (![urlStr isKindOfClass:[NSString class]] || urlStr.length == 0) return;
    
    NSString *epName = [ep[@"name"] description] ?: [NSString stringWithFormat:@"%ld", (long)(index + 1)];
    NSString *srvName = (self.currentStreamIndex < self.streams.count) ? (self.streams[self.currentStreamIndex][@"server_name"] ?: @"") : @"";
    NSString *title = (self.movieTitle.length > 0) ? self.movieTitle : @"Đang phát";
    NSString *epDisplay = [epName hasPrefix:@"Tập"] ? epName : [NSString stringWithFormat:@"Tập %@", epName];
    
    self.titleLabel.text = (srvName.length > 0)
        ? [NSString stringWithFormat:@"%@ — %@ (%@)", title, epDisplay, srvName]
        : [NSString stringWithFormat:@"%@ — %@", title, epDisplay];
    
    [[NSNotificationCenter defaultCenter] removeObserver:self name:AVPlayerItemDidPlayToEndTimeNotification object:nil];
    NSURL *videoURL = [NSURL URLWithString:urlStr];
    if (!videoURL) return;
    
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:videoURL];
    [self.player replaceCurrentItemWithPlayerItem:item];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(playerDidFinishPlaying:) name:AVPlayerItemDidPlayToEndTimeNotification object:item];
    
    [self.player play];
    [self.playPauseButton setTitle:@"❚❚" forState:UIControlStateNormal];
    [self.episodeCollectionView reloadData];
}

- (void)playerDidFinishPlaying:(NSNotification *)notification { [self nextEpisode]; }

- (void)togglePlayPause {
    if (self.player.rate > 0) { [self.player pause]; [self.playPauseButton setTitle:@"▶" forState:UIControlStateNormal]; }
    else { [self.player play]; [self.playPauseButton setTitle:@"❚❚" forState:UIControlStateNormal]; }
    [self resetHideTimer];
}

- (void)seekBackward10 {
    Float64 cur = CMTimeGetSeconds(self.player.currentTime);
    [self.player seekToTime:CMTimeMakeWithSeconds(MAX(0, cur - 10), 1)];
    [self resetHideTimer];
}

- (void)seekForward10 {
    Float64 cur = CMTimeGetSeconds(self.player.currentTime);
    Float64 dur = CMTimeGetSeconds(self.player.currentItem.duration);
    if (dur > 0) [self.player seekToTime:CMTimeMakeWithSeconds(MIN(dur, cur + 10), 1)];
    [self resetHideTimer];
}

- (void)prevEpisode { if (self.currentEpisodeIndex > 0) [self loadEpisodeAtIndex:self.currentEpisodeIndex - 1]; }
- (void)nextEpisode { if (self.currentEpisodeIndex + 1 < self.currentEpisodes.count) [self loadEpisodeAtIndex:self.currentEpisodeIndex + 1]; }

- (void)toggleDrawer {
    BOOL willShow = self.drawerView.hidden;
    self.drawerView.hidden = !willShow;
    self.centerControlsView.hidden = willShow;
    [self resetHideTimer];
}

// Bấm X: Chuyển sang PiP giống YouTube, giữ reference tĩnh để KHÔNG BỊ CRASH
- (void)closePlayer {
    if (self.pipController && self.pipController.isPictureInPicturePossible && !self.pipController.isPictureInPictureActive) {
        activePipPlayerVC = self;
        [self.pipController startPictureInPicture];
        return;
    }
    [self forceStopAndClean];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)forceStopAndClean {
    [self.hideControlsTimer invalidate];
    [self.player pause];
    [self.player replaceCurrentItemWithPlayerItem:nil];
    if (activePipPlayerVC == self) activePipPlayerVC = nil;
}

#pragma mark - AVPictureInPictureControllerDelegate (Chống crash 100%)

- (void)pictureInPictureControllerDidStartPictureInPicture:(AVPictureInPictureController *)pip {
    if (self.presentingViewController) {
        [self dismissViewControllerAnimated:YES completion:nil];
    }
}

- (void)pictureInPictureController:(AVPictureInPictureController *)pip restoreUserInterfaceForPictureInPictureStopWithCompletionHandler:(void (^)(BOOL))completionHandler {
    UIViewController *rootVC = [UIApplication sharedApplication].keyWindow.rootViewController;
    while (rootVC.presentedViewController) rootVC = rootVC.presentedViewController;
    if (!self.presentingViewController && rootVC) {
        [rootVC presentViewController:self animated:YES completion:^{ completionHandler(YES); }];
    } else {
        completionHandler(YES);
    }
}

- (void)pictureInPictureControllerDidStopPictureInPicture:(AVPictureInPictureController *)pip {
    if (!self.presentingViewController) {
        [self forceStopAndClean];
    }
}

#pragma mark - Ẩn/Hiện & CollectionView

- (void)handleScreenTap:(UITapGestureRecognizer *)gesture {
    CGPoint loc = [gesture locationInView:self.overlayView];
    if (!self.overlayView.hidden && !self.drawerView.hidden && CGRectContainsPoint(self.drawerView.frame, loc)) {
        [self resetHideTimer];
        return;
    }
    self.overlayView.hidden = !self.overlayView.hidden;
    if (!self.overlayView.hidden) [self resetHideTimer];
    else [self.hideControlsTimer invalidate];
}

- (void)resetHideTimer {
    [self.hideControlsTimer invalidate];
    self.hideControlsTimer = [NSTimer scheduledTimerWithTimeInterval:4.0 target:self selector:@selector(autoHideControls) userInfo:nil repeats:NO];
}

- (void)autoHideControls {
    if (self.drawerView.hidden && self.player.rate > 0) self.overlayView.hidden = YES;
}

- (void)sliderChanged:(UISlider *)sender {
    CMTime dur = self.player.currentItem.duration;
    if (CMTIME_IS_VALID(dur)) [self.player seekToTime:CMTimeMakeWithSeconds(CMTimeGetSeconds(dur) * sender.value, 1)];
    [self resetHideTimer];
}

- (void)updateProgressUI {
    CMTime cur = self.player.currentTime, dur = self.player.currentItem.duration;
    if (CMTIME_IS_NUMERIC(dur) && CMTimeGetSeconds(dur) > 0) {
        Float64 c = CMTimeGetSeconds(cur), d = CMTimeGetSeconds(dur);
        self.progressSlider.value = c / d;
        self.currentTimeLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)(c/60), (long)((NSInteger)c%60)];
        self.durationLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)(d/60), (long)((NSInteger)d%60)];
    }
}

- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)s { return self.currentEpisodes.count; }

- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    UICollectionViewCell *cell = [cv dequeueReusableCellWithReuseIdentifier:@"EpCell" forIndexPath:indexPath];
    for (UIView *v in cell.contentView.subviews) [v removeFromSuperview];
    
    NSDictionary *ep = self.currentEpisodes[indexPath.item];
    NSString *epName = [ep[@"name"] description] ?: [NSString stringWithFormat:@"%ld", (long)(indexPath.item + 1)];
    
    UILabel *lbl = [[UILabel alloc] initWithFrame:cell.contentView.bounds];
    lbl.text = [epName hasPrefix:@"Tập"] ? epName : [NSString stringWithFormat:@"Tập %@", epName];
    lbl.textAlignment = NSTextAlignmentCenter;
    lbl.font = [UIFont boldSystemFontOfSize:13];
    
    cell.layer.cornerRadius = cell.bounds.size.height / 2.0;
    cell.clipsToBounds = YES;
    
    if (indexPath.item == self.currentEpisodeIndex) {
        cell.backgroundColor = [UIColor colorWithRed:0.22 green:0.06 blue:0.06 alpha:1.0];
        cell.layer.borderWidth = 1.5;
        cell.layer.borderColor = RED_ACCENT.CGColor;
        lbl.textColor = RED_ACCENT;
    } else {
        cell.backgroundColor = [UIColor colorWithWhite:0.26 alpha:0.95];
        cell.layer.borderWidth = 0.0;
        lbl.textColor = [UIColor whiteColor];
    }
    [cell.contentView addSubview:lbl];
    return cell;
}

- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    [self loadEpisodeAtIndex:indexPath.item];
    [self toggleDrawer];
}

- (void)dealloc {
    [self.hideControlsTimer invalidate];
    if (self.timeObserver) [self.player removeTimeObserver:self.timeObserver];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
