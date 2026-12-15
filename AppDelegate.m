#import "PlayerViewController.h"
#import <AVFoundation/AVFoundation.h>
#import <AVKit/AVKit.h>

#define RED_ACCENT [UIColor colorWithRed:0.90 green:0.04 blue:0.08 alpha:1.0]

@interface PlayerViewController () <AVPictureInPictureControllerDelegate, UICollectionViewDataSource, UICollectionViewDelegate>

@property (nonatomic, strong) AVPlayer *player;
@property (nonatomic, strong) AVPlayerLayer *playerLayer;
@property (nonatomic, strong) AVPictureInPictureController *pipController;
@property (nonatomic, strong) id timeObserver;

@property (nonatomic, copy) NSString *movieTitle;
@property (nonatomic, strong) NSArray<NSDictionary *> *streams;
@property (nonatomic, strong) NSArray<NSDictionary *> *currentEpisodes;
@property (nonatomic, assign) NSInteger currentStreamIndex;
@property (nonatomic, assign) NSInteger currentEpisodeIndex;
@property (nonatomic, strong) NSDictionary *pendingPayload;

@property (nonatomic, strong) UIView *overlayView;
@property (nonatomic, strong) UIView *drawerView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIButton *pipButton;
@property (nonatomic, strong) UISegmentedControl *streamSegment;
@property (nonatomic, strong) UICollectionView *episodeCollectionView;
@property (nonatomic, strong) UISlider *progressSlider;
@property (nonatomic, strong) UILabel *currentTimeLabel;
@property (nonatomic, strong) UILabel *durationLabel;
@property (nonatomic, strong) UIButton *toggleDrawerButton;
@property (nonatomic, strong) NSTimer *hideControlsTimer;
@property (nonatomic, assign) BOOL controlsHidden;

@end

@implementation PlayerViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    
    [[AVAudioSession sharedInstance] setCategory:AVAudioSessionCategoryPlayback error:nil];
    [[AVAudioSession sharedInstance] setActive:YES error:nil];
    
    [self setupPlayer];
    [self setupDrawerAndPiP];
    
    if (self.pendingPayload) {
        [self loadNewPayload:self.pendingPayload];
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.playerLayer.frame = self.view.bounds;
    self.overlayView.frame = self.view.bounds;
}

- (void)loadNewPayload:(NSDictionary *)dict {
    if (!dict) return;
    self.pendingPayload = dict;
    if (!self.isViewLoaded) return;
    
    self.movieTitle = dict[@"title"] ?: dict[@"name"] ?: dict[@"movie_title"] ?: @"Đang phát";
    self.streams = dict[@"streams"] ?: dict[@"episodes"] ?: dict[@"servers"] ?: @[];
    self.currentStreamIndex = [dict[@"stream_index"] ?: dict[@"server_index"] ?: @0 integerValue];
    self.currentEpisodeIndex = [dict[@"episode_index"] ?: dict[@"ep_index"] ?: @0 integerValue];
    
    [self rebuildStreamSegment];
    [self reloadStreamData];
    
    if (self.currentEpisodes.count > 0) {
        [self loadEpisodeAtIndex:self.currentEpisodeIndex];
    } else {
        NSString *directUrl = dict[@"url"] ?: dict[@"link_m3u8"] ?: dict[@"stream_url"];
        if (directUrl.length > 0) {
            self.titleLabel.text = self.movieTitle;
            [self playStreamURLString:directUrl];
        }
    }
}

- (void)expandFromPiP {
    if (self.pipController.isPictureInPictureActive) {
        [self.pipController stopPictureInPicture];
    }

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










- (void)setupDrawerAndPiP {
    self.overlayView = [[UIView alloc] initWithFrame:self.view.bounds];
    self.overlayView.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.35];
    [self.view addSubview:self.overlayView];
    
    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    
    UIButton *closeBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    closeBtn.frame = CGRectMake(15, 20, 36, 36);
    [closeBtn setTitle:@"✕" forState:UIControlStateNormal];
    [closeBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [closeBtn addTarget:self action:@selector(closePlayer) forControlEvents:UIControlEventTouchUpInside];
    [self.overlayView addSubview:closeBtn];
    
    self.titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(55, 20, w - 130, 36)];
    self.titleLabel.textColor = [UIColor whiteColor];
    self.titleLabel.font = [UIFont boldSystemFontOfSize:16];
    [self.overlayView addSubview:self.titleLabel];
    
    self.pipButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.pipButton.frame = CGRectMake(w - 65, 22, 46, 32);
    [self.pipButton setTitle:@"PiP" forState:UIControlStateNormal];
    [self.pipButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.pipButton.backgroundColor = RED_ACCENT;
    self.pipButton.layer.cornerRadius = 6;
    self.pipButton.hidden = ![AVPictureInPictureController isPictureInPictureSupported];
    [self.pipButton addTarget:self action:@selector(togglePiP) forControlEvents:UIControlEventTouchUpInside];
    [self.overlayView addSubview:self.pipButton];
    
    self.drawerView = [[UIView alloc] initWithFrame:CGRectMake(15, 62, w - 30, 275)];
    self.drawerView.backgroundColor = [UIColor colorWithWhite:0.06 alpha:0.96];
    self.drawerView.layer.cornerRadius = 12;
    [self.overlayView addSubview:self.drawerView];
    
    UICollectionViewFlowLayout *layout = [[UICollectionViewFlowLayout alloc] init];
    CGFloat innerW = self.drawerView.bounds.size.width - 20;
    CGFloat itemWidth = (innerW - (6 * 8)) / 7.0;
    layout.itemSize = CGSizeMake(itemWidth, 36);
    layout.minimumInteritemSpacing = 8;
    layout.minimumLineSpacing = 8;
    
    self.episodeCollectionView = [[UICollectionView alloc] initWithFrame:CGRectMake(10, 54, innerW, 210) collectionViewLayout:layout];
    self.episodeCollectionView.backgroundColor = [UIColor clearColor];
    self.episodeCollectionView.dataSource = self;
    self.episodeCollectionView.delegate = self;
    [self.episodeCollectionView registerClass:[UICollectionViewCell class] forCellWithReuseIdentifier:@"EpCell"];
    [self.drawerView addSubview:self.episodeCollectionView];
    
    self.currentTimeLabel = [[UILabel alloc] initWithFrame:CGRectMake(20, h - 45, 55, 25)];
    self.currentTimeLabel.text = @"00:00";
    self.currentTimeLabel.textColor = [UIColor whiteColor];
    self.currentTimeLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
    [self.overlayView addSubview:self.currentTimeLabel];
    
    self.progressSlider = [[UISlider alloc] initWithFrame:CGRectMake(80, h - 45, w - 230, 25)];
    self.progressSlider.minimumTrackTintColor = RED_ACCENT;
    self.progressSlider.maximumTrackTintColor = [UIColor darkGrayColor];
    UIImage *thumb = [self circleThumbImageWithDiameter:11.0];
    [self.progressSlider setThumbImage:thumb forState:UIControlStateNormal];
    [self.progressSlider setThumbImage:thumb forState:UIControlStateHighlighted];
    [self.progressSlider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
    [self.overlayView addSubview:self.progressSlider];
    
    self.durationLabel = [[UILabel alloc] initWithFrame:CGRectMake(w - 145, h - 45, 55, 25)];
    self.durationLabel.text = @"00:00";
    self.durationLabel.textColor = [UIColor whiteColor];
    self.durationLabel.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightRegular];
    [self.overlayView addSubview:self.durationLabel];
    
    self.toggleDrawerButton = [UIButton buttonWithType:UIButtonTypeSystem];
    self.toggleDrawerButton.frame = CGRectMake(w - 85, h - 48, 65, 30);
    [self.toggleDrawerButton setTitle:@"≡ Tập" forState:UIControlStateNormal];
    [self.toggleDrawerButton setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.toggleDrawerButton.titleLabel.font = [UIFont boldSystemFontOfSize:14];
    [self.toggleDrawerButton addTarget:self action:@selector(toggleDrawer) forControlEvents:UIControlEventTouchUpInside];
    [self.overlayView addSubview:self.toggleDrawerButton];
    
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleScreenTap:)];
    tap.cancelsTouchesInView = NO;
    [self.view addGestureRecognizer:tap];
    [self resetHideTimer];
}

- (void)rebuildStreamSegment {
    [self.streamSegment removeFromSuperview];
    NSMutableArray *streamTitles = [NSMutableArray array];
    for (NSDictionary *item in self.streams) {
        NSString *name = item[@"server_name"] ?: item[@"name"] ?: item[@"title"] ?: @"Luồng phát";
        [streamTitles addObject:name];
    }
    if (streamTitles.count == 0) [streamTitles addObject:@"Mặc định"];
    
    self.streamSegment = [[UISegmentedControl alloc] initWithItems:streamTitles];
    self.streamSegment.frame = CGRectMake(10, 10, self.drawerView.bounds.size.width - 20, 34);
    if (self.currentStreamIndex >= streamTitles.count) self.currentStreamIndex = 0;
    self.streamSegment.selectedSegmentIndex = self.currentStreamIndex;
    self.streamSegment.tintColor = RED_ACCENT;
    [self.streamSegment setTitleTextAttributes:@{NSFontAttributeName: [UIFont boldSystemFontOfSize:12]} forState:UIControlStateNormal];
    [self.streamSegment addTarget:self action:@selector(streamChanged:) forControlEvents:UIControlEventValueChanged];
    [self.drawerView addSubview:self.streamSegment];
}



- (UIImage *)circleThumbImageWithDiameter:(CGFloat)diameter {
    UIGraphicsBeginImageContextWithOptions(CGSizeMake(diameter, diameter), NO, 0.0);
    CGContextRef ctx = UIGraphicsGetCurrentContext();
    CGContextSetFillColorWithColor(ctx, [UIColor whiteColor].CGColor);
    CGContextFillEllipseInRect(ctx, CGRectMake(0, 0, diameter, diameter));
    UIImage *img = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return img;
}

- (void)reloadStreamData {
    if (self.currentStreamIndex >= 0 && self.currentStreamIndex < self.streams.count) {
        NSDictionary *srv = self.streams[self.currentStreamIndex];
        self.currentEpisodes = srv[@"server_data"] ?: srv[@"episodes"] ?: srv[@"items"] ?: @[];
    } else {
        self.currentEpisodes = @[];
    }
    [self.episodeCollectionView reloadData];
}

- (void)streamChanged:(UISegmentedControl *)sender {
    self.currentStreamIndex = sender.selectedSegmentIndex;
    [self reloadStreamData];
    NSInteger nextEp = (self.currentEpisodeIndex < self.currentEpisodes.count) ? self.currentEpisodeIndex : 0;
    [self loadEpisodeAtIndex:nextEp];
}

- (void)loadEpisodeAtIndex:(NSInteger)index {
    if (index < 0 || index >= self.currentEpisodes.count) return;
    self.currentEpisodeIndex = index;
    
    NSDictionary *ep = self.currentEpisodes[index];
    NSString *urlStr = ep[@"link_m3u8"] ?: ep[@"url"] ?: ep[@"link"];
    NSString *epName = ep[@"name"] ?: [NSString stringWithFormat:@"%ld", (long)(index + 1)];
    NSDictionary *curSrv = (self.currentStreamIndex < self.streams.count) ? self.streams[self.currentStreamIndex] : nil;
    NSString *srvName = curSrv[@"server_name"] ?: curSrv[@"name"] ?: @"";
    
    self.titleLabel.text = [NSString stringWithFormat:@"%@ — Tập %@ (%@)", self.movieTitle ?: @"", epName, srvName];
    [self playStreamURLString:urlStr];
    [self.episodeCollectionView reloadData];
}

- (void)playStreamURLString:(NSString *)urlStr {
    [[NSNotificationCenter defaultCenter] removeObserver:self name:AVPlayerItemDidPlayToEndTimeNotification object:nil];
    NSURL *videoURL = [NSURL URLWithString:urlStr];
    if (!videoURL) return;
    
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:videoURL];
    [self.player replaceCurrentItemWithPlayerItem:item];
    
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(playerDidFinishPlaying:)
                                                 name:AVPlayerItemDidPlayToEndTimeNotification
                                               object:item];
    [self.player play];
}

- (void)playerDidFinishPlaying:(NSNotification *)notification {
    NSInteger nextIndex = self.currentEpisodeIndex + 1;
    if (nextIndex < self.currentEpisodes.count) {
        [self loadEpisodeAtIndex:nextIndex];
    }
}

- (void)toggleDrawer {
    self.drawerView.hidden = !self.drawerView.hidden;
    [self resetHideTimer];
}

- (void)togglePiP {
    if (self.pipController.isPictureInPictureActive) [self.pipController stopPictureInPicture];
    else [self.pipController startPictureInPicture];
}

- (void)sliderChanged:(UISlider *)sender {
    CMTime duration = self.player.currentItem.duration;
    if (CMTIME_IS_VALID(duration)) {
        [self.player seekToTime:CMTimeMakeWithSeconds(CMTimeGetSeconds(duration) * sender.value, 1)];
    }
}

- (void)updateProgressUI {
    CMTime current = self.player.currentTime;
    CMTime duration = self.player.currentItem.duration;
    if (CMTIME_IS_NUMERIC(duration) && CMTimeGetSeconds(duration) > 0) {
        Float64 cur = CMTimeGetSeconds(current);
        Float64 dur = CMTimeGetSeconds(duration);
        self.progressSlider.value = cur / dur;
        self.currentTimeLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)(cur/60), (long)((NSInteger)cur%60)];
        self.durationLabel.text = [NSString stringWithFormat:@"%02ld:%02ld", (long)(dur/60), (long)((NSInteger)dur%60)];










    }


}

- (void)closePlayer {
    [self.hideControlsTimer invalidate];
    [self.player pause];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)handleScreenTap:(UITapGestureRecognizer *)gesture {
    CGPoint loc = [gesture locationInView:self.overlayView];
    if (!self.overlayView.hidden && !self.drawerView.hidden && CGRectContainsPoint(self.drawerView.frame, loc)) {
        [self resetHideTimer];
        return;
    }
    self.controlsHidden = !self.controlsHidden;
    [UIView animateWithDuration:0.25 animations:^{
        self.overlayView.alpha = self.controlsHidden ? 0.0 : 1.0;
    } completion:^(BOOL finished) {
        self.overlayView.hidden = self.controlsHidden;
        if (!self.controlsHidden) [self resetHideTimer];
        else [self.hideControlsTimer invalidate];
    }];
}

- (void)resetHideTimer {
    [self.hideControlsTimer invalidate];
    self.hideControlsTimer = [NSTimer scheduledTimerWithTimeInterval:4.0 target:self selector:@selector(autoHideControls) userInfo:nil repeats:NO];
}

- (void)autoHideControls {
    if (self.drawerView.hidden && self.player.rate > 0) {
        self.controlsHidden = YES;
        [UIView animateWithDuration:0.25 animations:^{
            self.overlayView.alpha = 0.0;
        } completion:^(BOOL finished) {
            self.overlayView.hidden = YES;
        }];
    }
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return self.currentEpisodes.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    UICollectionViewCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"EpCell" forIndexPath:indexPath];
    for (UIView *v in cell.contentView.subviews) [v removeFromSuperview];
    
    NSDictionary *ep = self.currentEpisodes[indexPath.item];
    NSString *epName = ep[@"name"] ?: [NSString stringWithFormat:@"%ld", (long)(indexPath.item + 1)];
    
    UILabel *lbl = [[UILabel alloc] initWithFrame:cell.contentView.bounds];
    lbl.text = [epName hasPrefix:@"Tập"] ? epName : [NSString stringWithFormat:@"Tập %@", epName];
    lbl.textAlignment = NSTextAlignmentCenter;
    lbl.font = [UIFont boldSystemFontOfSize:13];
    
    cell.layer.cornerRadius = 18;
    cell.layer.borderWidth = 1.5;
    
    if (indexPath.item == self.currentEpisodeIndex) {
        cell.backgroundColor = [UIColor colorWithRed:0.25 green:0.05 blue:0.05 alpha:1.0];
        cell.layer.borderColor = RED_ACCENT.CGColor;
        lbl.textColor = RED_ACCENT;
    } else {
        cell.backgroundColor = [UIColor colorWithWhite:0.22 alpha:1.0];
        cell.layer.borderColor = [UIColor clearColor].CGColor;
        lbl.textColor = [UIColor whiteColor];
    }
    
    [cell.contentView addSubview:lbl];
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    [self loadEpisodeAtIndex:indexPath.item];
}

- (void)dealloc {
    [self.hideControlsTimer invalidate];
    if (self.timeObserver) [self.player removeTimeObserver:self.timeObserver];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
