#import <Social/Social.h>
#import <UIKit/UIKit.h>

#pragma clang diagnostic ignored "-Wdeprecated-declarations"
#pragma clang diagnostic ignored "-Wincomplete-implementation"

static const CGFloat RevenantComposeRowHeight = 44;
static const CGFloat RevenantComposeTableLimit = 176;

@interface RevenantComposeSheet : UIViewController <UITextViewDelegate, UITableViewDataSource, UITableViewDelegate>
@property (nonatomic, weak) SLComposeServiceViewController *owner;
@property (nonatomic, strong, readonly) UITextView *textView;
@property (nonatomic, strong, readonly) UILabel *placeholderLabel;
@property (nonatomic, strong, readonly) UILabel *counterLabel;
@property (nonatomic, strong, readonly) UITableView *table;
@property (nonatomic, strong, readonly) UIBarButtonItem *postItem;
- (void)reloadItems;
- (void)updateCounter:(NSNumber *)remaining;
- (void)updatePlaceholder:(NSString *)placeholder;
@end

@implementation RevenantComposeSheet {
    UITextView *_textView;
    UILabel *_placeholderLabel;
    UILabel *_counterLabel;
    UITableView *_table;
    UIBarButtonItem *_postItem;
}

@synthesize owner = _owner, textView = _textView, placeholderLabel = _placeholderLabel, counterLabel = _counterLabel, table = _table, postItem = _postItem;

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor groupTableViewBackgroundColor];

    _textView = [[UITextView alloc] initWithFrame:CGRectZero];
    _textView.font = [UIFont systemFontOfSize:16];
    _textView.backgroundColor = [UIColor whiteColor];
    _textView.delegate = self;
    _textView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:_textView];

    _placeholderLabel = [[UILabel alloc] initWithFrame:CGRectMake(9, 8, 302, 22)];
    _placeholderLabel.font = [UIFont systemFontOfSize:16];
    _placeholderLabel.textColor = [UIColor colorWithWhite:0.7 alpha:1];
    _placeholderLabel.backgroundColor = [UIColor clearColor];
    [_textView addSubview:_placeholderLabel];

    _counterLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _counterLabel.font = [UIFont boldSystemFontOfSize:14];
    _counterLabel.textColor = [UIColor grayColor];
    _counterLabel.backgroundColor = [UIColor clearColor];
    _counterLabel.textAlignment = NSTextAlignmentRight;
    _counterLabel.hidden = YES;
    [self.view addSubview:_counterLabel];

    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStyleGrouped];
    _table.dataSource = self;
    _table.delegate = self;
    _table.scrollEnabled = NO;
    [self.view addSubview:_table];

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(revenant_cancel:)];
    _postItem = [[UIBarButtonItem alloc] initWithTitle:@"Post" style:UIBarButtonItemStyleDone target:self action:@selector(revenant_post:)];
    _postItem.enabled = [_owner isContentValid];
    self.navigationItem.rightBarButtonItem = _postItem;
    _placeholderLabel.text = [_owner placeholder];
    [self updateCounter:[_owner charactersRemaining]];
}

- (void)viewDidLayoutSubviews
{
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    NSUInteger items = [self revenant_itemCount];
    CGFloat tableHeight = items ? MIN(RevenantComposeRowHeight * items + 20, RevenantComposeTableLimit) : 0;
    _table.frame = CGRectMake(0, CGRectGetMaxY(bounds) - tableHeight, CGRectGetWidth(bounds), tableHeight);
    _textView.frame = CGRectMake(0, 0, CGRectGetWidth(bounds), CGRectGetHeight(bounds) - tableHeight);
    _counterLabel.frame = CGRectMake(CGRectGetWidth(bounds) - 90, CGRectGetHeight(_textView.frame) - 24, 78, 20);
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];
    [_textView becomeFirstResponder];
}

- (NSUInteger)revenant_itemCount
{
    return [[_owner configurationItems] count];
}

- (void)reloadItems
{
    [_table reloadData];
    [self.view setNeedsLayout];
}

- (void)updateCounter:(NSNumber *)remaining
{
    _counterLabel.hidden = remaining == nil;
    _counterLabel.text = [remaining stringValue];
    _counterLabel.textColor = remaining && [remaining integerValue] < 0 ? [UIColor redColor] : [UIColor grayColor];
}

- (void)updatePlaceholder:(NSString *)placeholder
{
    _placeholderLabel.text = placeholder;
}

- (void)textViewDidChange:(UITextView *)textView
{
    _placeholderLabel.hidden = textView.text.length > 0;
    [_owner validateContent];
}

- (void)revenant_cancel:(id)sender
{
    [_owner didSelectCancel];
}

- (void)revenant_post:(id)sender
{
    [_owner didSelectPost];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView
{
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return [self revenant_itemCount];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    SLComposeSheetConfigurationItem *item = [_owner configurationItems][indexPath.row];
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"configuration"];
    if (!cell)
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:@"configuration"];
    cell.textLabel.text = item.title;
    cell.detailTextLabel.text = item.valuePending ? @"..." : item.value;
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    SLComposeSheetConfigurationItem *item = [_owner configurationItems][indexPath.row];
    if (item.tapHandler)
        item.tapHandler();
}

@end

@implementation SLComposeServiceViewController {
    UINavigationController *_navigation;
    RevenantComposeSheet *_sheet;
    NSNumber *_charactersRemaining;
    NSString *_placeholder;
    UIViewController *_autoCompletionViewController;
}

- (instancetype)initWithNibName:(NSString *)nibName bundle:(NSBundle *)bundle
{
    if ((self = [super initWithNibName:nibName bundle:bundle])) {
        _sheet = [[RevenantComposeSheet alloc] init];
        _sheet.owner = self;
        _navigation = [[UINavigationController alloc] initWithRootViewController:_sheet];
    }
    return self;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    [self addChildViewController:_navigation];
    _navigation.view.frame = self.view.bounds;
    _navigation.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:_navigation.view];
    [_navigation didMoveToParentViewController:self];
    [_sheet view];
}

- (UITextView *)textView
{
    return _sheet.textView;
}

- (NSString *)contentText
{
    return _sheet.textView.text;
}

- (NSString *)placeholder
{
    return _placeholder;
}

- (void)setPlaceholder:(NSString *)placeholder
{
    _placeholder = [placeholder copy];
    [_sheet updatePlaceholder:_placeholder];
}

- (NSNumber *)charactersRemaining
{
    return _charactersRemaining;
}

- (void)setCharactersRemaining:(NSNumber *)charactersRemaining
{
    _charactersRemaining = charactersRemaining;
    [_sheet updateCounter:_charactersRemaining];
    [self validateContent];
}

- (void)didSelectPost
{
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)didSelectCancel
{
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)cancel
{
    [self didSelectCancel];
}

- (BOOL)isContentValid
{
    return _charactersRemaining == nil || [_charactersRemaining integerValue] >= 0;
}

- (void)validateContent
{
    _sheet.postItem.enabled = [self isContentValid];
}

- (NSArray *)configurationItems
{
    return nil;
}

- (void)reloadConfigurationItems
{
    [_sheet reloadItems];
}

- (void)pushConfigurationViewController:(UIViewController *)viewController
{
    [_navigation pushViewController:viewController animated:YES];
}

- (void)popConfigurationViewController
{
    [_navigation popViewControllerAnimated:YES];
}

- (UIView *)loadPreviewView
{
    return nil;
}

- (void)presentationAnimationDidFinish
{
}

- (UIViewController *)autoCompletionViewController
{
    return _autoCompletionViewController;
}

- (void)setAutoCompletionViewController:(UIViewController *)autoCompletionViewController
{
    _autoCompletionViewController = autoCompletionViewController;
}

@end
