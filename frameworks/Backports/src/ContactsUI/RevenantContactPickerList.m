#import "RevenantContactsUI.h"

@implementation RevenantContactPickerList {
    NSArray<NSArray<RevenantContactPickerRow *> *> *_sections;
    NSArray<NSString *> *_sectionTitles;
    BOOL _indexed;
    BOOL _multiple;
    NSMutableArray *_chosen;
    void (^_chooser)(RevenantContactPickerList *, RevenantContactPickerRow *);
    void (^_done)(RevenantContactPickerList *, NSArray *);
    void (^_cancel)(RevenantContactPickerList *);
}

- (instancetype)initWithSections:(NSArray<NSArray<RevenantContactPickerRow *> *> *)sections
                   sectionTitles:(NSArray<NSString *> *)sectionTitles
                         indexed:(BOOL)indexed
                        multiple:(BOOL)multiple
                         chooser:(void (^)(RevenantContactPickerList *, RevenantContactPickerRow *))chooser
                            done:(void (^)(RevenantContactPickerList *, NSArray *))done
                          cancel:(void (^)(RevenantContactPickerList *))cancel
{
    if ((self = [super initWithStyle:UITableViewStylePlain])) {
        _sections = sections;
        _sectionTitles = sectionTitles;
        _indexed = indexed;
        _multiple = multiple;
        _chosen = [NSMutableArray array];
        _chooser = [chooser copy];
        _done = [done copy];
        _cancel = [cancel copy];
    }
    return self;
}

- (void)viewDidLoad
{
    [super viewDidLoad];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(revenant_cancel:)];
    if (_multiple)
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(revenant_done:)];
}

- (void)revenant_cancel:(id)sender
{
    if (_cancel)
        _cancel(self);
}

- (void)revenant_done:(id)sender
{
    if (_done) {
        NSMutableArray *objects = [NSMutableArray array];
        for (RevenantContactPickerRow *row in _chosen)
            [objects addObject:row.object];
        _done(self, objects);
    }
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView
{
    return _sections.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return _sections[section].count;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section
{
    return _indexed ? nil : _sectionTitles[section];
}

- (NSArray *)sectionIndexTitlesForTableView:(UITableView *)tableView
{
    return _indexed ? _sectionTitles : nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    RevenantContactPickerRow *row = _sections[indexPath.section][indexPath.row];
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"contact"];
    if (!cell)
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"contact"];
    cell.textLabel.text = row.title;
    cell.textLabel.textColor = row.enabled ? [UIColor blackColor] : [UIColor grayColor];
    cell.detailTextLabel.text = row.detail;
    cell.selectionStyle = row.enabled ? UITableViewCellSelectionStyleBlue : UITableViewCellSelectionStyleNone;
    cell.accessoryType = _multiple && [_chosen containsObject:row] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    RevenantContactPickerRow *row = _sections[indexPath.section][indexPath.row];
    if (!row.enabled)
        return;
    if (_multiple) {
        if ([_chosen containsObject:row])
            [_chosen removeObject:row];
        else
            [_chosen addObject:row];
        [tableView reloadRowsAtIndexPaths:@[indexPath] withRowAnimation:UITableViewRowAnimationNone];
        return;
    }
    if (_chooser)
        _chooser(self, row);
}

@end
