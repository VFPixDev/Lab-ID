#import "LabUI.h"

#import <CoreImage/CoreImage.h>

static UIColor *Surface(void){return UIColor.blackColor;}
static UIColor *Accent(void){return [UIColor colorWithRed:162/255.0 green:246/255.0 blue:210/255.0 alpha:1];}

UIView *LabLoginQRCard(NSURL *url){
 CIFilter *filter=[CIFilter filterWithName:@"CIQRCodeGenerator"];
 [filter setValue:[url.absoluteString dataUsingEncoding:NSUTF8StringEncoding] forKey:@"inputMessage"];
 [filter setValue:@"M" forKey:@"inputCorrectionLevel"];
 CIImage *code=filter.outputImage;if(!code)return nil;
 // Reserve four white modules outside the generated image.
 CGRect bounds=CGRectInset(code.extent,-4,-4);
 CIImage *white=[[CIImage imageWithColor:[CIColor colorWithRed:1 green:1 blue:1]]imageByCroppingToRect:bounds];
 CIImage *padded=[[code imageByCompositingOverImage:white]imageByApplyingTransform:CGAffineTransformMakeScale(8,8)];
 CGImageRef bitmap=[[CIContext contextWithOptions:nil]createCGImage:padded fromRect:padded.extent];if(!bitmap)return nil;
 UIImageView *qr=[[UIImageView alloc]initWithImage:[UIImage imageWithCGImage:bitmap]];CGImageRelease(bitmap);
 qr.translatesAutoresizingMaskIntoConstraints=NO;qr.contentMode=UIViewContentModeScaleAspectFit;
 qr.layer.magnificationFilter=kCAFilterNearest;qr.layer.minificationFilter=kCAFilterNearest;qr.isAccessibilityElement=NO;
 UIView *row=[UIView new],*card=[UIView new];card.translatesAutoresizingMaskIntoConstraints=NO;card.backgroundColor=UIColor.whiteColor;card.layer.cornerRadius=24;card.clipsToBounds=YES;
 [row addSubview:card];[card addSubview:qr];row.isAccessibilityElement=YES;row.accessibilityLabel=@"QR для входа в MAX. Подтвердите вход в своём аккаунте MAX.";row.accessibilityTraits=UIAccessibilityTraitImage;
 NSLayoutConstraint *width=[card.widthAnchor constraintEqualToAnchor:row.widthAnchor];width.priority=999;
 [NSLayoutConstraint activateConstraints:@[width,[card.widthAnchor constraintLessThanOrEqualToConstant:320],[card.heightAnchor constraintEqualToAnchor:card.widthAnchor],[card.centerXAnchor constraintEqualToAnchor:row.centerXAnchor],[card.topAnchor constraintEqualToAnchor:row.topAnchor],[card.bottomAnchor constraintEqualToAnchor:row.bottomAnchor],[qr.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],[qr.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],[qr.topAnchor constraintEqualToAnchor:card.topAnchor constant:16],[qr.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-16]]];return row;
}

@interface LabSettingsController ()
@property(nonatomic,strong) LabCore *core;
@property(nonatomic,copy) NSDictionary *actions;
@property(nonatomic,strong) NSArray *groups;
@end

@implementation LabSettingsController
- (instancetype)initWithCore:(LabCore *)core actions:(NSDictionary *)actions {
    if((self=[super initWithStyle:UITableViewStyleInsetGrouped])){self.core=core;self.actions=actions;self.title=@"Настройки";}
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor=Surface();self.tableView.backgroundColor=Surface();
    self.tableView.separatorColor=[UIColor colorWithWhite:1 alpha:0.07];
    self.tableView.estimatedRowHeight=72;self.tableView.rowHeight=UITableViewAutomaticDimension;
    self.tableView.contentInset=UIEdgeInsetsMake(0,0,20,0);
    self.navigationItem.largeTitleDisplayMode=UINavigationItemLargeTitleDisplayModeAlways;
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(closeSettings)];
    [self refresh];
}
- (void)closeSettings { self.tabBarController.selectedIndex=0; }
- (void)viewWillAppear:(BOOL)animated {[super viewWillAppear:animated];[self refresh];}
- (void)setLastError:(NSString *)lastError {_lastError=[lastError copy];[self refresh];}
- (void)refresh {
    NSMutableArray *groups=[NSMutableArray array];BOOL login=[self.core hasLogin];
    if(self.lastError.length)[groups addObject:@{@"title":@"Требуется внимание",@"rows":@[@{@"title":@"Не удалось завершить действие",@"detail":self.lastError,@"icon":@"exclamationmark.circle",@"key":@"report",@"warning":@YES}]}];
    if(!login)[groups addObject:@{@"title":@"Цифровой ID",@"rows":@[@{@"title":@"Войти в MAX",@"detail":@"Телефон или подтверждение в MAX",@"icon":@"person.text.rectangle",@"key":@"open"}]}];
    if(login){
        NSDictionary *prefs=self.core.preferences;
        BOOL boost=!prefs[@"brightness"]||[prefs[@"brightness"] boolValue];
        [groups addObject:@{@"title":@"Приложение",@"rows":@[
            @{@"title":@"Вид ID",@"detail":[prefs[@"display"] isEqual:@"native"]?@"Lab ID":@"MAX",@"icon":@"person.text.rectangle",@"key":@"display"},
            @{@"title":@"Яркость QR",@"detail":boost?@"Авто":@"Не менять",@"icon":@"sun.max",@"key":@"brightness"},
            @{@"title":@"Автоответчик",@"detail":[self.core.record[@"autoReply"][@"enabled"] boolValue]?@"Вкл.":@"Выкл.",@"icon":@"bubble.left.and.text.bubble.right",@"key":@"autoreply"}
        ]}];
        NSDictionary *bio=[self.core biometryInfo];
        BOOL face=[bio[@"type"] isEqual:@"face"],finger=[bio[@"type"] isEqual:@"fingerprint"];
        NSString *type=face?@"Face ID":finger?@"Touch ID":@"Биометрия";
        NSInteger seconds=[prefs[@"lockDelay"]?:@30 integerValue];
        [groups addObject:@{@"title":@"Защита",@"rows":@[
            @{@"title":type,@"detail":![bio[@"available"] boolValue]?@"Недоступно":[bio[@"tokenSaved"] boolValue]?@"Настроено":@"Проверить",@"icon":face?@"faceid":finger?@"touchid":@"lock.shield",@"key":@"biometry"},
            @{@"title":@"Блокировка",@"detail":seconds==0?@"Сразу":seconds==120?@"Через 2 мин":@"Через 30 с",@"icon":@"lock",@"key":@"lock"}
        ]}];
        BOOL photo=[self.core.photoUntil timeIntervalSinceNow]>0,documents=[self.core.pendingStateUntil timeIntervalSinceNow]>0;
        if(photo||documents)[groups addObject:@{@"title":@"Госуслуги",@"footer":@"Отмена завершит только ожидание в Lab ID. Ваш Цифровой ID сохранится.",@"rows":@[@{@"title":photo?@"Ожидаем возврат с фото":@"Ожидаем подтверждение",@"detail":@"После завершения вернитесь в Lab ID",@"icon":@"arrow.uturn.backward.circle",@"key":@"open"},@{@"title":@"Отменить ожидание",@"icon":@"xmark.circle",@"key":@"cancel"}]}];
    }
    NSString *version=[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"]?:@"";
    [groups addObject:@{@"title":@"Поддержка",@"footer":[NSString stringWithFormat:@"Lab ID %@",version],@"rows":@[@{@"title":@"Поделиться отчётом",@"icon":@"square.and.arrow.up",@"key":@"report"}]}];
    if(login)[groups addObject:@{@"title":@"",@"rows":@[@{@"title":@"Выйти на этом устройстве",@"icon":@"rectangle.portrait.and.arrow.right",@"key":@"logout",@"destructive":@YES}]}];
    self.groups=groups;if(self.isViewLoaded)[self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView{return self.groups.count;}
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section{return [self.groups[section][@"rows"]count];}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section{return self.groups[section][@"title"];}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section{return self.groups[section][@"footer"];}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell=[tableView dequeueReusableCellWithIdentifier:@"setting"]?:[[UITableViewCell alloc]initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"setting"];
    NSDictionary *row=self.groups[indexPath.section][@"rows"][indexPath.row];
    BOOL stack=UIContentSizeCategoryIsAccessibilityCategory(self.traitCollection.preferredContentSizeCategory)||[row[@"detail"] length]>14;
    UIListContentConfiguration *c=stack?[UIListContentConfiguration subtitleCellConfiguration]:[UIListContentConfiguration valueCellConfiguration];c.text=row[@"title"];c.secondaryText=row[@"detail"];
    c.textProperties.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];c.textProperties.color=[row[@"destructive"]boolValue]?UIColor.systemRedColor:UIColor.labelColor;c.textProperties.numberOfLines=0;
    c.secondaryTextProperties.color=UIColor.secondaryLabelColor;c.secondaryTextProperties.numberOfLines=0;c.textToSecondaryTextVerticalPadding=5;
    c.image=[UIImage systemImageNamed:row[@"icon"]];c.imageProperties.tintColor=[row[@"destructive"]boolValue]?UIColor.systemRedColor:[row[@"warning"]boolValue]?UIColor.systemOrangeColor:Accent();c.imageProperties.maximumSize=CGSizeMake(23,23);c.imageToTextPadding=16;c.directionalLayoutMargins=NSDirectionalEdgeInsetsMake(15,16,15,16);
    cell.contentConfiguration=c;cell.backgroundColor=UIColor.secondarySystemBackgroundColor;
    cell.accessoryType=[row[@"destructive"]boolValue]?UITableViewCellAccessoryNone:UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];NSString *key=self.groups[indexPath.section][@"rows"][indexPath.row][@"key"];void(^action)(void)=self.actions[key];if(action)action();
}
@end

// Keep the two controllers alive so that opening Settings never reloads
// the official page or discards its in-memory PIN and navigation state.
@implementation LabShellController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor=Surface();
    self.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 180000
    if (@available(iOS 18.0, *)) [self setTabBarHidden:YES animated:NO];
    else
#endif
    self.tabBar.hidden=YES;
}
- (void)refreshTabs {
    UINavigationController *home=(UINavigationController *)self.viewControllers.firstObject;
    UIBarButtonItem *gear=home.topViewController.navigationItem.rightBarButtonItem;
    BOOL warning=self.viewControllers.lastObject.tabBarItem.badgeValue.length>0;
    gear.tintColor=warning?UIColor.systemOrangeColor:UIColor.labelColor;
    gear.accessibilityLabel=warning?@"Настройки, требуется внимание":@"Настройки";
}
- (UIViewController *)childViewControllerForStatusBarStyle {return self.selectedViewController;}
@end

NSArray<UIColor *> *LabEdgeColors(UIImage *image) {
    if(!image.CGImage)return nil;uint8_t bytes[16]={0};CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
    CGContextRef context=CGBitmapContextCreate(bytes,3,1,8,16,space,kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);CGColorSpaceRelease(space);if(!context)return nil;
    CGContextSetInterpolationQuality(context,kCGInterpolationLow);CGContextDrawImage(context,CGRectMake(0,0,3,1),image.CGImage);CGContextRelease(context);
    NSMutableArray *colors=[NSMutableArray array];for(int i=0;i<3;i++){CGFloat a=bytes[i*4+3]/255.0;if(a<0.5)return nil;[colors addObject:[UIColor colorWithRed:MIN(1,bytes[i*4]/255.0/a) green:MIN(1,bytes[i*4+1]/255.0/a) blue:MIN(1,bytes[i*4+2]/255.0/a) alpha:1]];}return colors;
}
