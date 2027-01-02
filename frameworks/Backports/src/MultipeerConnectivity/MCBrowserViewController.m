#import "RevenantMCPrivate.h"
#import <UIKit/UIKit.h>
#import <MultipeerConnectivity/MCBrowserViewController.h>

static const CGFloat kRevenantBrowserBarHeight = 44;
static const NSTimeInterval kRevenantBrowserInvitationTimeout = 30;

@interface MCBrowserViewController () <MCNearbyServiceBrowserDelegate, UITableViewDataSource, UITableViewDelegate>
@end

@implementation MCBrowserViewController {
    MCNearbyServiceBrowser *_browser;
    MCSession *_session;
    NSMutableArray *_peers;
    __weak id<MCBrowserViewControllerDelegate> _delegate;
    NSUInteger _minimumNumberOfPeers;
    NSUInteger _maximumNumberOfPeers;
    UINavigationBar *_bar;
    UINavigationItem *_item;
    UITableView *_table;
}

- (instancetype)initWithServiceType:(NSString *)serviceType session:(MCSession *)session
{
    MCNearbyServiceBrowser *browser = [[MCNearbyServiceBrowser alloc] initWithPeer:session.myPeerID serviceType:serviceType];
    return [self initWithBrowser:browser session:session];
}

- (instancetype)initWithBrowser:(MCNearbyServiceBrowser *)browser session:(MCSession *)session
{
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _browser = browser;
        _session = session;
        _peers = [NSMutableArray array];
        _minimumNumberOfPeers = 1;
        _maximumNumberOfPeers = kMCSessionMaximumNumberOfPeers;
        _browser.delegate = self;
        [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(sessionStateChanged:) name:RevenantMCSessionStateChanged object:_session];
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _table.delegate = nil;
    _table.dataSource = nil;
}

- (MCNearbyServiceBrowser *)browser
{
    return _browser;
}

- (MCSession *)session
{
    return _session;
}

- (id<MCBrowserViewControllerDelegate>)delegate
{
    return _delegate;
}

- (void)setDelegate:(id<MCBrowserViewControllerDelegate>)delegate
{
    _delegate = delegate;
}

- (NSUInteger)minimumNumberOfPeers
{
    return _minimumNumberOfPeers;
}

- (void)setMinimumNumberOfPeers:(NSUInteger)minimumNumberOfPeers
{
    _minimumNumberOfPeers = minimumNumberOfPeers;
    [self updateDoneButton];
}

- (NSUInteger)maximumNumberOfPeers
{
    return _maximumNumberOfPeers;
}

- (void)setMaximumNumberOfPeers:(NSUInteger)maximumNumberOfPeers
{
    _maximumNumberOfPeers = maximumNumberOfPeers;
    [self updateDoneButton];
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor groupTableViewBackgroundColor];
    _bar = [[UINavigationBar alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, kRevenantBrowserBarHeight)];
    _bar.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _item = [[UINavigationItem alloc] initWithTitle:@"Nearby Players"];
    _item.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancelPressed:)];
    _item.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(donePressed:)];
    _bar.items = @[_item];
    [self.view addSubview:_bar];
    _table = [[UITableView alloc] initWithFrame:CGRectMake(0, kRevenantBrowserBarHeight, self.view.bounds.size.width, self.view.bounds.size.height - kRevenantBrowserBarHeight) style:UITableViewStylePlain];
    _table.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _table.dataSource = self;
    _table.delegate = self;
    [self.view addSubview:_table];
    [self updateDoneButton];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [_browser startBrowsingForPeers];
}

- (void)viewDidDisappear:(BOOL)animated
{
    [super viewDidDisappear:animated];
    [_browser stopBrowsingForPeers];
}

- (void)updateDoneButton
{
    NSUInteger connected = _session.connectedPeers.count;
    _item.rightBarButtonItem.enabled = connected >= _minimumNumberOfPeers && connected <= _maximumNumberOfPeers;
}

- (void)sessionStateChanged:(NSNotification *)notification
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [self updateDoneButton];
        [_table reloadData];
    });
}

- (void)cancelPressed:(id)sender
{
    [self.delegate browserViewControllerWasCancelled:self];
}

- (void)donePressed:(id)sender
{
    [self.delegate browserViewControllerDidFinish:self];
}

- (void)browser:(MCNearbyServiceBrowser *)browser foundPeer:(MCPeerID *)peerID withDiscoveryInfo:(NSDictionary *)info
{
    if ([self.delegate respondsToSelector:@selector(browserViewController:shouldPresentNearbyPeer:withDiscoveryInfo:)] && ![self.delegate browserViewController:self shouldPresentNearbyPeer:peerID withDiscoveryInfo:info]) {
        return;
    }
    if (![_peers containsObject:peerID]) {
        [_peers addObject:peerID];
        [_table reloadData];
    }
}

- (void)browser:(MCNearbyServiceBrowser *)browser lostPeer:(MCPeerID *)peerID
{
    [_peers removeObject:peerID];
    [_table reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView
{
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return _peers.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    static NSString *identifier = @"RevenantNearbyPeer";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (cell == nil) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
    }
    MCPeerID *peer = _peers[indexPath.row];
    cell.textLabel.text = peer.displayName;
    BOOL connected = [_session.connectedPeers containsObject:peer];
    cell.accessoryType = connected ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    MCPeerID *peer = _peers[indexPath.row];
    if (![_session.connectedPeers containsObject:peer]) {
        [_browser invitePeer:peer toSession:_session withContext:nil timeout:kRevenantBrowserInvitationTimeout];
    }
}

@end
