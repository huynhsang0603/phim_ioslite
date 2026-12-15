#import "PlayerViewController.h"
#import <AVFoundation/AVFoundation.h>
#import <CoreMedia/CoreMedia.h>

@interface PlayerViewController () <UICollectionViewDataSource, UICollectionViewDelegate>
@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, strong) AVPlayerLayer *playerLayer;
@property (nonatomic, strong) UIView *overlayView;
@property (nonatomic, strong) UIView *pipOverlay;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *hlsLabel;
@property (nonatomic, strong) UILabel *curTimeLabel;
@property (nonatomic, strong) UILabel *durTimeLabel;
@property (nonatomic, strong) UISlider *slider;
@property (nonatomic, strong) UIButton *playPauseBtn;
@property (nonatomic, strong) UIButton *pipPlayBtn;
@property (nonatomic, strong) UIButton *epToggleBtn;
@property (nonatomic, strong) UIView *drawerView;
@property (nonatomic, strong) UIScrollView *serverScroll;
@property (nonatomic, strong) UICollectionView *epGrid;
@property (nonatomic, strong) id timeObserver;
@property (nonatomic, assign) BOOL isSeeking;
@property (nonatomic, assign) BOOL isPiP;
@property (nonatomic, strong) NSTimer *hideTimer;

@end

@implementation PlayerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.view.clipsToBounds = YES;
    self.player = [[AVPlayer alloc] init];
    self.playerLayer = [AVPlayerLayer playerLayerWithPlayer:self.player];
    self.playerLayer.videoGravity = AVLayerVideoGravityResizeAspect;
    [self.view.layer addSublayer:self.playerLayer];
        // Lớp phủ tăng độ tương phản & chiều sâu màu sắc (Siêu nhẹ, không tốn RAM)
    CALayer *contrastLayer = [CALayer layer];
    contrastLayer.frame = self.view.bounds;
    contrastLayer.backgroundColor = [UIColor colorWithWhite:0.5 alpha:0.12].CGColor;
    contrastLayer.compositingFilter = @"overlayBlendMode";
    contrastLayer.name = @"contrastOverlay";
    [self.view.layer addSublayer:contrastLayer];

    [self setupFullUI];
    [self setupDrawerAndPiP];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(onVideoDidFinish:)
                                                 name:AVPlayerItemDidPlayToEndTimeNotification
                                               object:nil];

}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.playerLayer.frame = self.view.bounds;
        for (CALayer *layer in self.view.layer.sublayers) {
        if ([layer.name isEqualToString:@"contrastOverlay"]) layer.frame = self.view.bounds;
    }

    self.overlayView.frame = self.view.bounds;
    self.pipOverlay.frame = self.view.bounds;
}

- (UIImage *)iconWithType:(NSInteger)type size:(CGFloat)s {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(s, s), NO, 0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    [[UIColor whiteColor] setFill];
    [[UIColor whiteColor] setStroke];
    CGContextSetLineWidth(ctx, 2.0);
    CGFloat m = s * 0.28, r = s - m, c = s * 0.5;
    if (type == 1) { // Play (Tam giác)
        CGContextMoveToPoint(ctx, m + 2, m);
        CGContextAddLineToPoint(ctx, r, c);
        CGContextAddLineToPoint(ctx, m + 2, r);
        CGContextClosePath(ctx); CGContextFillPath(ctx);
    } else if (type == 2) { // Pause (2 vạch)
        CGFloat w = s * 0.12;
        CGContextFillRect(ctx, CGRectMake(c - w - 2.5, m, w, r - m));
        CGContextFillRect(ctx, CGRectMake(c + 2.5, m, w, r - m));
    } else if (type == 3) { // Prev |<
        CGContextFillRect(ctx, CGRectMake(m, m + 2, 2.5, r - m - 4));
        CGContextMoveToPoint(ctx, r, m + 2);
        CGContextAddLineToPoint(ctx, m + 4, c);
        CGContextAddLineToPoint(ctx, r, r - 2);
        CGContextClosePath(ctx); CGContextFillPath(ctx);
    } else if (type == 4) { // Next >|
        CGContextFillRect(ctx, CGRectMake(r - 2.5, m + 2, 2.5, r - m - 4));
        CGContextMoveToPoint(ctx, m, m + 2);
        CGContextAddLineToPoint(ctx, r - 4, c);
        CGContextAddLineToPoint(ctx, m, r - 2);
        CGContextClosePath(ctx); CGContextFillPath(ctx);
    } else if (type == 5 || type == 6) { // Vòng xoay -10 / +10
        BOOL isFwd = (type == 6);
        CGContextAddArc(ctx, c, c, s * 0.26, isFwd ? -M_PI_2 : -M_PI_2, isFwd ? M_PI * 1.1 : -M_PI * 2.1, !isFwd);
        CGContextStrokePath(ctx);
    }
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}
- (UIButton *)makeIconBtn:(NSInteger)icoType size:(CGFloat)s tag:(NSInteger)tag subText:(NSString *)sub {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(0, 0, s, s);
    b.layer.cornerRadius = s / 2.0;
    b.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.55];
    if (icoType > 0) [b setImage:[self iconWithType:icoType size:s] forState:UIControlStateNormal];
    if (sub) {
        UILabel *lbl = [[UILabel alloc] initWithFrame:b.bounds];
        lbl.text = sub;
        lbl.textColor = [UIColor whiteColor];
        lbl.font = [UIFont boldSystemFontOfSize:9];
        lbl.textAlignment = NSTextAlignmentCenter;
        [b addSubview:lbl];
    }
    b.tag = tag;
    [b addTarget:self action:@selector(onBtnTap:) forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)setupFullUI {
    self.overlayView = [[UIView alloc] initWithFrame:self.view.bounds];
    
    [self.view addSubview:self.overlayView];

    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    closeBtn.frame = CGRectMake(16, 14, 40, 40);
    closeBtn.layer.cornerRadius = 20;
    closeBtn.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.65];
    closeBtn.layer.borderWidth = 1.0;
    closeBtn.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.22].CGColor;
    [closeBtn setTitle:@"✕" forState:UIControlStateNormal];
    [closeBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    closeBtn.titleLabel.font = [UIFont boldSystemFontOfSize:17];
    closeBtn.tag = 1;
    [closeBtn addTarget:self action:@selector(onBtnTap:) forControlEvents:UIControlEventTouchUpInside];
    [self.overlayView addSubview:closeBtn];

    self.titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(66, 14, self.view.bounds.size.width - 82, 40)];
    self.titleLabel.textColor = [UIColor whiteColor];
    self.titleLabel.font = [UIFont boldSystemFontOfSize:15];
    self.titleLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.overlayView addSubview:self.titleLabel];


    
    

   CGFloat w = self.view.bounds.size.width, h = self.view.bounds.size.height;


    UIView *cBox = [[UIView alloc] initWithFrame:CGRectMake((w - 310)/2, (h - 56)/2, 310, 56)];
    cBox.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.overlayView addSubview:cBox];

    UIButton *prevB = [self makeIconBtn:3 size:40 tag:2 subText:nil]; prevB.frame = CGRectMake(0, 8, 40, 40);
    UIButton *rwB = [self makeIconBtn:5 size:44 tag:3 subText:@"10"]; rwB.frame = CGRectMake(58, 6, 44, 44);
    self.playPauseBtn = [self makeIconBtn:2 size:56 tag:4 subText:nil]; self.playPauseBtn.frame = CGRectMake(127, 0, 56, 56);
    UIButton *ffB = [self makeIconBtn:6 size:44 tag:5 subText:@"10"]; ffB.frame = CGRectMake(208, 6, 44, 44);
    UIButton *nextB = [self makeIconBtn:4 size:40 tag:6 subText:nil]; nextB.frame = CGRectMake(270, 8, 40, 40);
    [cBox addSubview:prevB]; [cBox addSubview:rwB]; [cBox addSubview:self.playPauseBtn]; [cBox addSubview:ffB]; [cBox addSubview:nextB];

       // Khung viên thuốc tối thống nhất ở cạnh dưới
    UIView *botBox = [[UIView alloc] initWithFrame:CGRectMake(16, h - 50, w - 32, 38)];
    botBox.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.82];
    botBox.layer.cornerRadius = 19;
    botBox.layer.borderWidth = 0.8;
    botBox.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.15].CGColor;
    botBox.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    [self.overlayView addSubview:botBox];

    CGFloat bw = botBox.bounds.size.width;

    self.curTimeLabel = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, 44, 38)];
    self.curTimeLabel.text = @"00:00";
    self.curTimeLabel.textColor = [UIColor whiteColor];
    self.curTimeLabel.font = [UIFont boldSystemFontOfSize:12];
    [botBox addSubview:self.curTimeLabel];

    self.slider = [[UISlider alloc] initWithFrame:CGRectMake(62, 4, bw - 210, 30)];
    self.slider.minimumTrackTintColor = [UIColor colorWithRed:0.90 green:0.04 blue:0.08 alpha:1.0];
    self.slider.maximumTrackTintColor = [UIColor colorWithWhite:1.0 alpha:0.25];
    self.slider.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    [self.slider addTarget:self action:@selector(sliderTouchDown) forControlEvents:UIControlEventTouchDown];
    [self.slider addTarget:self action:@selector(sliderTouchUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    [botBox addSubview:self.slider];

    self.durTimeLabel = [[UILabel alloc] initWithFrame:CGRectMake(bw - 142, 0, 44, 38)];
    self.durTimeLabel.text = @"00:00";
    self.durTimeLabel.textColor = [UIColor whiteColor];
    self.durTimeLabel.font = [UIFont boldSystemFontOfSize:12];
    self.durTimeLabel.textAlignment = NSTextAlignmentRight;
    self.durTimeLabel.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [botBox addSubview:self.durTimeLabel];

    self.epToggleBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    self.epToggleBtn.frame = CGRectMake(bw - 90, 4, 82, 30);
    self.epToggleBtn.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.12];
    self.epToggleBtn.layer.cornerRadius = 15;
    [self.epToggleBtn setTitle:@"≡ Tập" forState:UIControlStateNormal];
    self.epToggleBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    self.epToggleBtn.tag = 7;
    self.epToggleBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [self.epToggleBtn addTarget:self action:@selector(onBtnTap:) forControlEvents:UIControlEventTouchUpInside];
    [botBox addSubview:self.epToggleBtn];

}
- (void)setupDrawerAndPiP {
    CGFloat w = self.view.bounds.size.width;
    self.drawerView = [[UIView alloc] initWithFrame:CGRectMake(16, 56, w - 32, 120)];
    self.drawerView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.45];
    self.drawerView.layer.borderWidth = 0.8;
    self.drawerView.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.22].CGColor;
    self.drawerView.layer.cornerRadius = 10;
    self.drawerView.hidden = YES;
    self.drawerView.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.overlayView addSubview:self.drawerView];


    self.serverScroll = [[UIScrollView alloc] initWithFrame:CGRectMake(8, 6, self.drawerView.bounds.size.width - 16, 34)];
    self.serverScroll.showsHorizontalScrollIndicator = NO;
    self.serverScroll.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.drawerView addSubview:self.serverScroll];

    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    layout.minimumInteritemSpacing = 8;
    layout.minimumLineSpacing = 8;
    layout.sectionInset = UIEdgeInsetsMake(8, 8, 8, 8);
    CGFloat itemW = MAX(62, (self.drawerView.bounds.size.width - 16 - 9 * 8) / 10.0);
    layout.itemSize = CGSizeMake(itemW, 32);

    self.epGrid = [[UICollectionView alloc] initWithFrame:CGRectMake(0, 44, self.drawerView.bounds.size.width, self.drawerView.bounds.size.height - 44) collectionViewLayout:layout];
    self.epGrid.backgroundColor = [UIColor clearColor];
    self.epGrid.dataSource = self;
    self.epGrid.delegate = self;
    self.epGrid.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.epGrid registerClass:[UICollectionViewCell class] forCellWithReuseIdentifier:@"epCell"];
    [self.drawerView addSubview:self.epGrid];

    // Giao diện thu nhỏ PiP góc phải dưới (giống ảnh 3)
    self.pipOverlay = [[UIView alloc] initWithFrame:self.view.bounds];
    self.pipOverlay.hidden = YES;
    [self.view addSubview:self.pipOverlay];

    UIButton *pipClose = [self makeIconBtn:0 size:26 tag:8 subText:@"✕"];
    pipClose.frame = CGRectMake(8, 8, 26, 26);
    [self.pipOverlay addSubview:pipClose];

    UIButton *pipExpand = [self makeIconBtn:0 size:26 tag:9 subText:@"⤢"];
    pipExpand.frame = CGRectMake(self.view.bounds.size.width - 34, 8, 26, 26);
    pipExpand.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [self.pipOverlay addSubview:pipExpand];

    self.pipPlayBtn = [self makeIconBtn:2 size:38 tag:4 subText:nil];
    self.pipPlayBtn.center = CGPointMake(self.view.bounds.size.width / 2.0, self.view.bounds.size.height / 2.0);
    self.pipPlayBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.pipOverlay addSubview:self.pipPlayBtn];
}
- (void)loadNewPayload:(NSDictionary *)dict {
    self.movieTitle = dict[@"movie"] ?: @"Phim";
    self.curServerTitle = dict[@"curTitle"] ?: @"";
    self.servers = dict[@"servers"] ?: @[];
    self.currentIndex = [dict[@"index"] integerValue];
    self.currentServerIndex = 0;
    for (NSInteger i = 0; i < self.servers.count; i++) {
        if ([self.servers[i][@"title"] isEqualToString:self.curServerTitle]) {
            self.currentServerIndex = i;
            break;
        }
    }
    [self rebuildServerTabs];
    [self loadEpisodeAtIndex:self.currentIndex];
}

- (void)rebuildServerTabs {
    for (UIView *v in self.serverScroll.subviews) [v removeFromSuperview];
    CGFloat x = 4;
    for (NSInteger i = 0; i < self.servers.count; i++) {
        NSString *t = self.servers[i][@"title"] ?: @"Server";
        UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
        [b setTitle:t forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont boldSystemFontOfSize:12];
        CGFloat bw = MAX(80, t.length * 8 + 20);
        b.frame = CGRectMake(x, 2, bw, 28);
        b.layer.cornerRadius = 5;
        b.backgroundColor = (i == self.currentServerIndex) ? [UIColor colorWithWhite:0.35 alpha:0.9] : [UIColor clearColor];
        b.tag = 100 + i;
        [b addTarget:self action:@selector(onServerTap:) forControlEvents:UIControlEventTouchUpInside];
        [self.serverScroll addSubview:b];
        x += bw + 6;
    }
    self.serverScroll.contentSize = CGSizeMake(x, 32);
}
- (void)resizeDrawerToFit {
    NSInteger count = [self currentEpisodes].count;
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    CGFloat drawerW = w - 32;
    NSInteger cols = MAX(1, (NSInteger)((drawerW - 8) / 70.0));
    NSInteger rows = MAX(1, (NSInteger)ceil((double)count / (double)cols));

    CGFloat neededH = 44 + rows * 40 + 12;
    CGFloat maxH = h * 0.58;
    CGFloat finalH = MIN(neededH, maxH);
    // Đặt bảng nằm sát ngay phía trên thanh điều khiển dưới đáy màn hình
    self.drawerView.frame = CGRectMake(16, h - 48 - finalH, drawerW, finalH);
    self.epGrid.frame = CGRectMake(0, 44, drawerW, finalH - 44);
}

- (void)onServerTap:(UIButton *)sender {
    self.currentServerIndex = sender.tag - 100;
    [self rebuildServerTabs];
    [self resizeDrawerToFit];
    [self loadEpisodeAtIndex:self.currentIndex];
}

- (NSArray *)currentEpisodes {
    if (self.currentServerIndex < 0 || self.currentServerIndex >= self.servers.count) return @[];
    return self.servers[self.currentServerIndex][@"episodes"] ?: @[];
}

- (void)loadEpisodeAtIndex:(NSInteger)idx {
    NSArray *eps = [self currentEpisodes];
    if (idx < 0 || idx >= eps.count) return;
    self.currentIndex = idx;
    NSDictionary *ep = eps[idx];
    NSString *epName = ep[@"name"] ?: [NSString stringWithFormat:@"%ld", (long)(idx + 1)];
    if ([epName.lowercaseString rangeOfString:@"tập"].location == NSNotFound) epName = [NSString stringWithFormat:@"Tập %@", epName];
    NSString *sTitle = (self.currentServerIndex < self.servers.count) ? self.servers[self.currentServerIndex][@"title"] : @"";
    NSString *grp = sTitle.length > 0 ? [NSString stringWithFormat:@" (%@)", sTitle] : @"";
    self.titleLabel.text = [NSString stringWithFormat:@"%@ — %@%@", self.movieTitle, epName, grp];

    if (self.timeObserver) { [self.player removeTimeObserver:self.timeObserver]; self.timeObserver = nil; }
    [self.player pause];
    [self.player replaceCurrentItemWithPlayerItem:nil];

    NSURL *url = [NSURL URLWithString:ep[@"url"] ?: @""];
    if (!url) return;
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:url];
    if (@available(iOS 10.0, *)) { item.preferredForwardBufferDuration = 15.0; }
    [self.player replaceCurrentItemWithPlayerItem:item];
    [self.player play];
    [self updatePlayIcons:YES];

    __weak typeof(self) weakSelf = self;
    self.timeObserver = [self.player addPeriodicTimeObserverForInterval:CMTimeMake(1, 1) queue:dispatch_get_main_queue() usingBlock:^(CMTime time) {
        if (weakSelf.isSeeking) return;
        Float64 cur = CMTimeGetSeconds(time);
        Float64 dur = CMTimeGetSeconds(weakSelf.player.currentItem.duration);
        if (!isnan(cur)) weakSelf.curTimeLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)((NSInteger)cur/60), (long)((NSInteger)cur%60)];
        if (!isnan(dur) && dur > 0) {
            weakSelf.durTimeLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)((NSInteger)dur/60), (long)((NSInteger)dur%60)];
            weakSelf.slider.value = cur / dur;
        }
    }];
    [self.epGrid reloadData];
    [self resetHideTimer];
}
- (void)updatePlayIcons:(BOOL)playing {
    UIImage *ico = [self iconWithType:(playing ? 2 : 1) size:56];
    UIImage *pipIco = [self iconWithType:(playing ? 2 : 1) size:38];
    [self.playPauseBtn setImage:ico forState:UIControlStateNormal];
    [self.pipPlayBtn setImage:pipIco forState:UIControlStateNormal];
}

- (void)enterPiP {
    self.isPiP = YES;
    self.drawerView.hidden = YES;
    self.overlayView.hidden = YES;
    self.pipOverlay.hidden = NO;
    CGRect pBounds = self.parentViewController.view.bounds;
    CGFloat pw = MIN(310, pBounds.size.width * 0.42);
    CGFloat ph = pw * 9.0 / 16.0;
    [UIView animateWithDuration:0.22 animations:^{
        self.view.frame = CGRectMake(pBounds.size.width - pw - 16, pBounds.size.height - ph - 16, pw, ph);
        self.view.layer.cornerRadius = 10;
        self.view.layer.borderWidth = 1.0;
        self.view.layer.borderColor = [UIColor colorWithWhite:0.35 alpha:0.8].CGColor;
    }];
}

- (void)expandFromPiP {
    self.isPiP = NO;
    self.pipOverlay.hidden = YES;
    self.overlayView.hidden = NO;
    [UIView animateWithDuration:0.22 animations:^{
        self.view.frame = self.parentViewController.view.bounds;
        self.view.layer.cornerRadius = 0;
        self.view.layer.borderWidth = 0;
    }];
    [self resetHideTimer];
}



- (void)onBtnTap:(UIButton *)sender {
    if (sender.tag == 1) { [self enterPiP]; }
    else if (sender.tag == 8) {
        if (self.timeObserver) { [self.player removeTimeObserver:self.timeObserver]; self.timeObserver = nil; }
        [self.player pause];
        [self.player replaceCurrentItemWithPlayerItem:nil];
        [self.view removeFromSuperview];
        [self removeFromParentViewController];
    } else if (sender.tag == 9) { [self expandFromPiP]; }
    else if (sender.tag == 2) { [self loadEpisodeAtIndex:self.currentIndex - 1]; }
    else if (sender.tag == 3) { [self seekBy:-10]; }
    else if (sender.tag == 4) {
        if (self.player.rate > 0) { [self.player pause]; [self updatePlayIcons:NO]; }
        else { [self.player play]; [self updatePlayIcons:YES]; }
    } else if (sender.tag == 5) { [self seekBy:10]; }
    else if (sender.tag == 6) { [self loadEpisodeAtIndex:self.currentIndex + 1]; }
    else if (sender.tag == 7) {
        [self resizeDrawerToFit];
        self.drawerView.hidden = !self.drawerView.hidden;
        [self.epToggleBtn setTitle:(self.drawerView.hidden ? @"≡ Tập" : @"✕ Tập") forState:UIControlStateNormal];
    }
    [self resetHideTimer];
}

- (void)seekBy:(Float64)offset {
    Float64 cur = CMTimeGetSeconds(self.player.currentTime);
    if (!isnan(cur)) [self.player seekToTime:CMTimeMakeWithSeconds(MAX(0, cur + offset), 1)];
}

- (void)sliderTouchDown { self.isSeeking = YES; }
- (void)sliderChanged:(UISlider *)s {
    Float64 dur = CMTimeGetSeconds(self.player.currentItem.duration);
    if (!isnan(dur) && dur > 0) self.curTimeLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)((NSInteger)(s.value*dur)/60), (long)((NSInteger)(s.value*dur)%60)];
}
- (void)sliderTouchUp {
    Float64 dur = CMTimeGetSeconds(self.player.currentItem.duration);
    if (!isnan(dur) && dur > 0) {
        [self.player seekToTime:CMTimeMakeWithSeconds(self.slider.value * dur, 1) completionHandler:^(BOOL f) { self.isSeeking = NO; }];
    } else { self.isSeeking = NO; }
    [self resetHideTimer];
}

- (void)resetHideTimer {
    [self.hideTimer invalidate];
    self.hideTimer = nil;
    if (self.isPiP || !self.drawerView.hidden || self.isSeeking || self.player.rate == 0) return;
    self.hideTimer = [NSTimer scheduledTimerWithTimeInterval:5.0 target:self selector:@selector(autoHideOverlay) userInfo:nil repeats:NO];
}

- (void)autoHideOverlay {
    if (!self.drawerView.hidden || self.isSeeking || self.player.rate == 0) return;
    [UIView animateWithDuration:0.25 animations:^{
        self.overlayView.alpha = 0.0;
    }];
}


- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (self.isPiP) return;
    UITouch *touch = [touches anyObject];
    CGPoint pt = [touch locationInView:self.view];
    
    // Nếu đang mở bảng chọn tập và chạm ra ngoài bảng -> Đóng bảng
    if (!self.drawerView.hidden && !CGRectContainsPoint(self.drawerView.frame, pt)) {
        self.drawerView.hidden = YES;
        [self.epToggleBtn setTitle:@"≡ Tập" forState:UIControlStateNormal];
        [self resetHideTimer];
        return;
    }
    
    // Chạm vào vùng trống trên màn hình -> Ẩn hoặc hiện thanh điều khiển
    if (self.overlayView.alpha < 0.5) {
        [UIView animateWithDuration:0.2 animations:^{ self.overlayView.alpha = 1.0; }];
        [self resetHideTimer];
    } else {
        [self.hideTimer invalidate];
        self.drawerView.hidden = YES;
        [self.epToggleBtn setTitle:@"≡ Tập" forState:UIControlStateNormal];
        [UIView animateWithDuration:0.2 animations:^{ self.overlayView.alpha = 0.0; }];
    }
}



- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)sec { return [self currentEpisodes].count; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)cv cellForItemAtIndexPath:(NSIndexPath *)ip {
    UICollectionViewCell *cell = [cv dequeueReusableCellWithReuseIdentifier:@"epCell" forIndexPath:ip];
    for (UIView *v in cell.contentView.subviews) [v removeFromSuperview];
    UILabel *lbl = [[UILabel alloc] initWithFrame:cell.contentView.bounds];
    NSString *name = [self currentEpisodes][ip.item][@"name"] ?: @"";
    lbl.text = ([name.lowercaseString rangeOfString:@"tập"].location == NSNotFound) ? [NSString stringWithFormat:@"Tập %@", name] : name;
    lbl.textAlignment = NSTextAlignmentCenter;
    lbl.font = [UIFont boldSystemFontOfSize:11];
    lbl.textColor = [UIColor whiteColor];
    lbl.layer.cornerRadius = 15;
    lbl.clipsToBounds = YES;
        if (ip.item == self.currentIndex) {
        lbl.backgroundColor = [UIColor colorWithRed:0.35 green:0.08 blue:0.10 alpha:0.9];
        lbl.layer.borderWidth = 1.5;
        lbl.layer.borderColor = [UIColor colorWithRed:0.90 green:0.04 blue:0.08 alpha:1.0].CGColor;
    } else {

        lbl.backgroundColor = [UIColor colorWithWhite:0.22 alpha:0.85];
        lbl.layer.borderWidth = 0;
    }
    [cell.contentView addSubview:lbl];
    return cell;
}
- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)ip {
    self.drawerView.hidden = YES;
    [self.epToggleBtn setTitle:@"≡ Tập" forState:UIControlStateNormal];
    [self loadEpisodeAtIndex:ip.item];
}
- (void)onVideoDidFinish:(NSNotification *)note {
    if (note.object == self.player.currentItem) {
        if (self.currentIndex + 1 < [self currentEpisodes].count) {
            [self loadEpisodeAtIndex:self.currentIndex + 1];
        } else {
            [self updatePlayIcons:NO];
        }
    }
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];

}
@end
