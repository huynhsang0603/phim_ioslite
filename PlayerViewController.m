#import "PlayerViewController.h"
#import <AVFoundation/AVFoundation.h>

@interface PlayerViewController () <UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, strong) AVPlayerLayer *playerLayer;
@property (nonatomic, strong) UIView *overlayView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *curTimeLabel;
@property (nonatomic, strong) UILabel *durTimeLabel;
@property (nonatomic, strong) UISlider *slider;
@property (nonatomic, strong) UIButton *playPauseBtn;
@property (nonatomic, strong) UITableView *epTableView;
@property (nonatomic, strong) id timeObserver;
@property (nonatomic, assign) BOOL isSeeking;
@end

@implementation PlayerViewController

- (BOOL)prefersStatusBarHidden { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskLandscape; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    
    self.player = [[AVPlayer alloc] init];
    self.playerLayer = [AVPlayerLayer playerLayerWithPlayer:self.player];
    self.playerLayer.videoGravity = AVLayerVideoGravityResizeAspect;
    [self.view.layer addSublayer:self.playerLayer];
    
    [self setupUI];
    [self loadEpisodeAtIndex:self.currentIndex];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.playerLayer.frame = self.view.bounds;
    self.overlayView.frame = self.view.bounds;
}
- (UIButton *)makeCircleBtn:(NSString *)title size:(CGFloat)s tag:(NSInteger)tag {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeCustom];
    b.frame = CGRectMake(0, 0, s, s);
    b.layer.cornerRadius = s / 2.0;
    b.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.55];
    [b setTitle:title forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    b.tag = tag;
    [b addTarget:self action:@selector(onBtnTap:) forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)setupUI {
    self.overlayView = [[UIView alloc] initWithFrame:self.view.bounds];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(toggleOverlay)];
    tap.cancelsTouchesInView = NO;
    [self.overlayView addGestureRecognizer:tap];
    [self.view addSubview:self.overlayView];

    UIButton *closeBtn = [self makeCircleBtn:@"✕" size:34 tag:1];
    closeBtn.frame = CGRectMake(16, 14, 34, 34);
    [self.overlayView addSubview:closeBtn];

    self.titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(60, 14, self.view.bounds.size.width - 140, 34)];
    self.titleLabel.textColor = [UIColor whiteColor];
    self.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    self.titleLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.overlayView addSubview:self.titleLabel];

    UILabel *hls = [[UILabel alloc] initWithFrame:CGRectMake(self.view.bounds.size.width - 65, 18, 48, 24)];
    hls.text = @"HLS";
    hls.textColor = [UIColor whiteColor];
    hls.font = [UIFont boldSystemFontOfSize:11];
    hls.textAlignment = NSTextAlignmentCenter;
    hls.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.8];
    hls.layer.cornerRadius = 12;
    hls.clipsToBounds = YES;
    hls.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [self.overlayView addSubview:hls];
}
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    UIView *centerBox = [[UIView alloc] initWithFrame:CGRectMake((w - 310)/2, (h - 56)/2, 310, 56)];
    centerBox.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin | UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleBottomMargin;
    [self.overlayView addSubview:centerBox];

    UIButton *prevB = [self makeCircleBtn:@"|<" size:42 tag:2];
    prevB.frame = CGRectMake(0, 7, 42, 42);
    UIButton *rwB = [self makeCircleBtn:@"-10" size:44 tag:3];
    rwB.frame = CGRectMake(58, 6, 44, 44);
    self.playPauseBtn = [self makeCircleBtn:@"||" size:56 tag:4];
    self.playPauseBtn.frame = CGRectMake(127, 0, 56, 56);
    UIButton *ffB = [self makeCircleBtn:@"+10" size:44 tag:5];
    ffB.frame = CGRectMake(208, 6, 44, 44);
    UIButton *nextB = [self makeCircleBtn:@">|" size:42 tag:6];
    nextB.frame = CGRectMake(268, 7, 42, 42);

    [centerBox addSubview:prevB];
    [centerBox addSubview:rwB];
    [centerBox addSubview:self.playPauseBtn];
    [centerBox addSubview:ffB];
    [centerBox addSubview:nextB];

    UIView *botBox = [[UIView alloc] initWithFrame:CGRectMake(16, h - 44, w - 32, 34)];
    botBox.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    [self.overlayView addSubview:botBox];

    self.curTimeLabel = [[UILabel alloc] initWithFrame:CGRectMake(0, 0, 48, 34)];
    self.curTimeLabel.text = @"00:00";
    self.curTimeLabel.textColor = [UIColor whiteColor];
    self.curTimeLabel.font = [UIFont systemFontOfSize:11];
    [botBox addSubview:self.curTimeLabel];

    self.slider = [[UISlider alloc] initWithFrame:CGRectMake(50, 2, w - 210, 30)];
    self.slider.minimumTrackTintColor = [UIColor colorWithRed:0.25 green:0.85 blue:0.75 alpha:1.0];
    self.slider.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [self.slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    [self.slider addTarget:self action:@selector(sliderTouchDown) forControlEvents:UIControlEventTouchDown];
    [self.slider addTarget:self action:@selector(sliderTouchUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside];
    [botBox addSubview:self.slider];

    self.durTimeLabel = [[UILabel alloc] initWithFrame:CGRectMake(w - 155, 0, 48, 34)];
    self.durTimeLabel.text = @"00:00";
    self.durTimeLabel.textColor = [UIColor whiteColor];
    self.durTimeLabel.font = [UIFont systemFontOfSize:11];
    self.durTimeLabel.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [botBox addSubview:self.durTimeLabel];

    UIButton *epBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    epBtn.frame = CGRectMake(w - 102, 2, 70, 30);
    epBtn.backgroundColor = [UIColor colorWithWhite:0.15 alpha:0.85];
    epBtn.layer.cornerRadius = 6;
    [epBtn setTitle:@"≡ Tập" forState:UIControlStateNormal];
    epBtn.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    epBtn.tag = 7;
    epBtn.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [epBtn addTarget:self action:@selector(onBtnTap:) forControlEvents:UIControlEventTouchUpInside];
    [botBox addSubview:epBtn];

    self.epTableView = [[UITableView alloc] initWithFrame:CGRectMake(w - 190, 56, 174, h - 110) style:UITableViewStylePlain];
    self.epTableView.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.92];
    self.epTableView.layer.cornerRadius = 8;
    self.epTableView.dataSource = self;
    self.epTableView.delegate = self;
    self.epTableView.hidden = YES;
    self.epTableView.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleHeight;
    [self.overlayView addSubview:self.epTableView];
}
- (void)loadEpisodeAtIndex:(NSInteger)idx {
    if (idx < 0 || idx >= self.episodes.count) return;
    self.currentIndex = idx;
    NSDictionary *ep = self.episodes[idx];
    NSString *epName = ep[@"name"] ?: [NSString stringWithFormat:@"%ld", (long)(idx + 1)];
    if ([epName.lowercaseString rangeOfString:@"tập"].location == NSNotFound) {
        epName = [NSString stringWithFormat:@"Tập %@", epName];
    }
    NSString *grp = self.groupTitle.length > 0 ? [NSString stringWithFormat:@" (%@)", self.groupTitle] : @"";
    self.titleLabel.text = [NSString stringWithFormat:@"%@ — %@%@", self.movieTitle, epName, grp];

    if (self.timeObserver) {
        [self.player removeTimeObserver:self.timeObserver];
        self.timeObserver = nil;
    }
    [self.player pause];
    [self.player replaceCurrentItemWithPlayerItem:nil];

    NSURL *url = [NSURL URLWithString:ep[@"url"] ?: @""];
    if (!url) return;
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:url];
    if (@available(iOS 10.0, *)) { item.preferredForwardBufferDuration = 15.0; }
    [self.player replaceCurrentItemWithPlayerItem:item];
    [self.player play];
    [self.playPauseBtn setTitle:@"||" forState:UIControlStateNormal];

    __weak typeof(self) weakSelf = self;
    self.timeObserver = [self.player addPeriodicTimeObserverForInterval:CMTimeMake(1, 1) queue:dispatch_get_main_queue() usingBlock:^(CMTime time) {
        if (weakSelf.isSeeking) return;
        Float64 cur = CMTimeGetSeconds(time);
        Float64 dur = CMTimeGetSeconds(weakSelf.player.currentItem.duration);
        if (!isnan(cur)) weakSelf.curTimeLabel.text = [weakSelf fmtTime:cur];
        if (!isnan(dur) && dur > 0) {
            weakSelf.durTimeLabel.text = [weakSelf fmtTime:dur];
            weakSelf.slider.value = cur / dur;
        }
    }];
    [self.epTableView reloadData];
}

- (NSString *)fmtTime:(Float64)sec {
    NSInteger s = (NSInteger)sec;
    return [NSString stringWithFormat:@"%02ld:%02ld", (long)(s / 60), (long)(s % 60)];
}

- (void)onBtnTap:(UIButton *)sender {
    if (sender.tag == 1) {
        if (self.timeObserver) [self.player removeTimeObserver:self.timeObserver];
        [self.player pause];
        [self.player replaceCurrentItemWithPlayerItem:nil];
        [self dismissViewControllerAnimated:YES completion:nil];
    } else if (sender.tag == 2) { [self loadEpisodeAtIndex:self.currentIndex - 1]; }
    else if (sender.tag == 3) { [self seekBy:-10]; }
    else if (sender.tag == 4) {
        if (self.player.rate > 0) {
            [self.player pause];
            [sender setTitle:@"▶" forState:UIControlStateNormal];
        } else {
            [self.player play];
            [sender setTitle:@"||" forState:UIControlStateNormal];
        }
    } else if (sender.tag == 5) { [self seekBy:10]; }
    else if (sender.tag == 6) { [self loadEpisodeAtIndex:self.currentIndex + 1]; }
    else if (sender.tag == 7) { self.epTableView.hidden = !self.epTableView.hidden; }
}

- (void)seekBy:(Float64)offset {
    Float64 cur = CMTimeGetSeconds(self.player.currentTime);
    if (!isnan(cur)) [self.player seekToTime:CMTimeMakeWithSeconds(MAX(0, cur + offset), 1)];
}

- (void)sliderTouchDown { self.isSeeking = YES; }
- (void)sliderChanged:(UISlider *)s {
    Float64 dur = CMTimeGetSeconds(self.player.currentItem.duration);
    if (!isnan(dur) && dur > 0) self.curTimeLabel.text = [self fmtTime:s.value * dur];
}
- (void)sliderTouchUp {
    Float64 dur = CMTimeGetSeconds(self.player.currentItem.duration);
    if (!isnan(dur) && dur > 0) {
        [self.player seekToTime:CMTimeMakeWithSeconds(self.slider.value * dur, 1) completionHandler:^(BOOL finished) {
            self.isSeeking = NO;
        }];
    } else { self.isSeeking = NO; }
}

- (void)toggleOverlay {
    BOOL hide = !self.titleLabel.hidden;
    for (UIView *v in self.overlayView.subviews) {
        if (v != self.epTableView) v.hidden = hide;
    }
    if (hide) self.epTableView.hidden = YES;
}

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)sec { return self.episodes.count; }
- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *cell = [tv dequeueReusableCellWithIdentifier:@"c"] ?: [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"c"];
    cell.backgroundColor = [UIColor clearColor];
    cell.textLabel.font = [UIFont systemFontOfSize:13];
    cell.textLabel.textColor = (ip.row == self.currentIndex) ? [UIColor colorWithRed:0.25 green:0.85 blue:0.75 alpha:1.0] : [UIColor whiteColor];
    cell.textLabel.text = self.episodes[ip.row][@"name"] ?: @"Tập";
    return cell;
}
- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    self.epTableView.hidden = YES;
    [self loadEpisodeAtIndex:ip.row];
}
@end
