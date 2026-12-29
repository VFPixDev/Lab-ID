#import "LabUI.h"
#import "LabLayout.h"
#import <CoreImage/CoreImage.h>

static UIColor *Surface(void){return [UIColor colorWithRed:16/255.0 green:20/255.0 blue:22/255.0 alpha:1];}
static UIColor *Accent(void){return [UIColor colorWithRed:182/255.0 green:245/255.0 blue:208/255.0 alpha:1];}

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
    UIView *header=[[UIView alloc]initWithFrame:CGRectMake(0,0,320,96)];
    UIImageView *brand=[[UIImageView alloc]initWithImage:[UIImage imageNamed:@"Brand"]];
    brand.translatesAutoresizingMaskIntoConstraints=NO;brand.contentMode=UIViewContentModeScaleAspectFit;
    brand.layer.cornerRadius=15;brand.clipsToBounds=YES;[header addSubview:brand];
    UILabel *title=[UILabel new];title.text=@"Lab ID";title.font=[UIFont preferredFontForTextStyle:UIFontTextStyleTitle2];title.adjustsFontForContentSizeCategory=YES;title.textColor=UIColor.labelColor;
    UILabel *subtitle=[UILabel new];subtitle.text=@"Ваш ID. Ваше устройство.";subtitle.font=[UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];subtitle.adjustsFontForContentSizeCategory=YES;subtitle.textColor=UIColor.secondaryLabelColor;subtitle.numberOfLines=0;
    UIStackView *copy=[[UIStackView alloc]initWithArrangedSubviews:@[title,subtitle]];copy.axis=UILayoutConstraintAxisVertical;copy.spacing=4;copy.translatesAutoresizingMaskIntoConstraints=NO;[header addSubview:copy];
    [NSLayoutConstraint activateConstraints:@[[brand.leadingAnchor constraintEqualToAnchor:header.leadingAnchor constant:24],[brand.centerYAnchor constraintEqualToAnchor:header.centerYAnchor],[brand.widthAnchor constraintEqualToConstant:54],[brand.heightAnchor constraintEqualToConstant:54],[copy.leadingAnchor constraintEqualToAnchor:brand.trailingAnchor constant:16],[copy.trailingAnchor constraintEqualToAnchor:header.trailingAnchor constant:-24],[copy.centerYAnchor constraintEqualToAnchor:header.centerYAnchor]]];
    self.tableView.tableHeaderView=header;[self refresh];
}
- (void)viewWillAppear:(BOOL)animated {[super viewWillAppear:animated];[self refresh];}
- (void)setLastError:(NSString *)lastError {_lastError=[lastError copy];[self refresh];}
- (void)refresh {
    NSMutableArray *groups=[NSMutableArray array];BOOL login=[self.core hasLogin];
    if(self.lastError.length)[groups addObject:@{@"title":@"Требуется внимание",@"rows":@[@{@"title":@"Не удалось завершить действие",@"detail":self.lastError,@"icon":@"exclamationmark.circle",@"key":@"report",@"warning":@YES}]}];
    if(!login)[groups addObject:@{@"title":@"Цифровой ID",@"rows":@[@{@"title":@"Войти в MAX",@"detail":@"Телефон или подтверждение в MAX",@"icon":@"person.text.rectangle",@"key":@"open"}]}];
    else [groups addObject:@{@"title":@"Приложение",@"rows":@[@{@"title":@"Отображение ID",@"detail":[self.core.preferences[@"display"]isEqual:@"native"]?@"Нативный Lab ID":@"Оригинальный MAX",@"icon":@"rectangle.on.rectangle",@"key":@"display"},@{@"title":@"Автоответчик",@"detail":[self.core.record[@"autoReply"][@"enabled"]boolValue]?@"При входе · новым собеседникам":@"Выключен",@"icon":@"bubble.left.and.text.bubble.right",@"key":@"autoreply"}]}];
    if(login){
        NSDictionary *bio=[self.core biometryInfo];BOOL face=[bio[@"type"]isEqual:@"face"],finger=[bio[@"type"]isEqual:@"fingerprint"];NSString *bioTitle=face?@"Face ID":finger?@"Touch ID":@"Биометрия";BOOL available=[bio[@"available"]boolValue],configured=[bio[@"tokenSaved"]boolValue];
        [groups addObject:@{@"title":@"Защита",@"footer":@"Защита Цифрового ID настраивается на его странице после ввода ПИН-кода.",@"rows":@[@{@"title":bioTitle,@"detail":!available?@"Недоступен на этом устройстве":configured?@"Защищённый вход настроен":@"Проверить на этом устройстве",@"icon":face?@"faceid":finger?@"touchid":@"lock.shield",@"key":@"biometry"},@{@"title":@"Блокировка приложения",@"detail":@"Интервал после сворачивания",@"icon":@"lock",@"key":@"lock"},@{@"title":@"Яркость QR",@"detail":(!self.core.preferences[@"brightness"]||[self.core.preferences[@"brightness"]boolValue])?@"Повышать на экране QR":@"Не изменять",@"icon":@"sun.max",@"key":@"brightness"}]}];
        BOOL photo=[self.core.photoUntil timeIntervalSinceNow]>0,documents=[self.core.pendingStateUntil timeIntervalSinceNow]>0;
        if(photo||documents)[groups addObject:@{@"title":@"Госуслуги",@"footer":@"Отмена завершит только ожидание в Lab ID. Ваш Цифровой ID сохранится.",@"rows":@[@{@"title":photo?@"Ожидаем возврат с фото":@"Ожидаем подтверждение",@"detail":@"После завершения вернитесь в Lab ID",@"icon":@"arrow.uturn.backward.circle",@"key":@"open"},@{@"title":@"Отменить ожидание",@"icon":@"xmark.circle",@"key":@"cancel"}]}];
    }
    NSString *version=[NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"]?:@"";
    [groups addObject:@{@"title":@"Поддержка",@"footer":[NSString stringWithFormat:@"Lab ID %@ · Устройство: Lab ID",version],@"rows":@[@{@"title":@"Поделиться отчётом",@"detail":@"Без кодов, документов и паролей",@"icon":@"square.and.arrow.up",@"key":@"report"}]}];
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
    UIListContentConfiguration *c=[UIListContentConfiguration subtitleCellConfiguration];c.text=row[@"title"];c.secondaryText=row[@"detail"];
    c.textProperties.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];c.textProperties.color=[row[@"destructive"]boolValue]?UIColor.systemRedColor:UIColor.labelColor;c.textProperties.numberOfLines=0;
    c.secondaryTextProperties.color=UIColor.secondaryLabelColor;c.secondaryTextProperties.numberOfLines=0;c.textToSecondaryTextVerticalPadding=5;
    c.image=[UIImage systemImageNamed:row[@"icon"]];c.imageProperties.tintColor=[row[@"destructive"]boolValue]?UIColor.systemRedColor:[row[@"warning"]boolValue]?UIColor.systemOrangeColor:Accent();c.imageProperties.maximumSize=CGSizeMake(23,23);c.imageToTextPadding=16;c.directionalLayoutMargins=NSDirectionalEdgeInsetsMake(16,18,16,18);
    cell.contentConfiguration=c;cell.backgroundColor=[UIColor colorWithRed:26/255.0 green:32/255.0 blue:35/255.0 alpha:1];
    cell.accessoryType=[row[@"key"]isEqual:@"open"]?UITableViewCellAccessoryDisclosureIndicator:UITableViewCellAccessoryNone;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];NSString *key=self.groups[indexPath.section][@"rows"][indexPath.row][@"key"];void(^action)(void)=self.actions[key];if(action)action();
}
@end

// Keep UITabBarController responsible for containment and the system safe area.
// A public UIView supplies predictable icon-only content within its existing bar.
@interface LabTabChrome : UIView
@property(nonatomic,strong) NSArray<UIButton *> *buttons;
@property(nonatomic,strong) UILabel *badge;
@property(nonatomic,copy) void(^select)(NSUInteger);
- (void)updateItems:(NSArray<UITabBarItem *> *)items selected:(NSUInteger)selected;
@end
@implementation LabTabChrome
- (instancetype)initWithFrame:(CGRect)frame{
 if((self=[super initWithFrame:frame])){self.backgroundColor=[UIColor colorWithRed:23/255.0 green:28/255.0 blue:31/255.0 alpha:1];NSMutableArray *buttons=[NSMutableArray array];for(NSUInteger i=0;i<2;i++){UIButton *b=[UIButton buttonWithType:UIButtonTypeCustom];b.tag=i;[b setImage:[UIImage systemImageNamed:(i?@"slider.horizontal.3":@"qrcode") withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:24 weight:UIImageSymbolWeightRegular]] forState:UIControlStateNormal];b.contentHorizontalAlignment=UIControlContentHorizontalAlignmentCenter;b.contentVerticalAlignment=UIControlContentVerticalAlignmentCenter;b.imageView.contentMode=UIViewContentModeScaleAspectFit;[b addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];[self addSubview:b];[buttons addObject:b];}self.buttons=buttons;self.badge=[UILabel new];self.badge.backgroundColor=UIColor.systemRedColor;self.badge.textColor=UIColor.whiteColor;self.badge.font=[UIFont systemFontOfSize:11 weight:UIFontWeightBold];self.badge.textAlignment=NSTextAlignmentCenter;self.badge.layer.cornerRadius=8;self.badge.clipsToBounds=YES;self.badge.userInteractionEnabled=NO;self.badge.isAccessibilityElement=NO;[self.buttons[1]addSubview:self.badge];self.badge.hidden=YES;}
 return self;
}
- (void)tap:(UIButton *)button{if(self.select)self.select(button.tag);}
- (void)updateItems:(NSArray<UITabBarItem *> *)items selected:(NSUInteger)selected{
 for(NSUInteger i=0;i<self.buttons.count;i++){UIButton *b=self.buttons[i];b.tintColor=i==selected?Accent():[UIColor colorWithWhite:0.55 alpha:1];b.accessibilityLabel=i<items.count?items[i].accessibilityLabel:(i?@"Настройки":@"Цифровой ID");b.accessibilityTraits=UIAccessibilityTraitButton|(i==selected?UIAccessibilityTraitSelected:0);}
 self.badge.text=items.count>1?items[1].badgeValue:nil;self.badge.hidden=!self.badge.text.length;
 if(!self.badge.hidden)self.buttons[1].accessibilityLabel=@"Настройки, требуется внимание";
 [self setNeedsLayout];
}
- (void)layoutSubviews{[super layoutSubviews];CGFloat bottom=MAX(self.safeAreaInsets.bottom,self.window.safeAreaInsets.bottom);for(NSUInteger i=0;i<self.buttons.count;i++){LabRect r=LabTabHitFrame(self.bounds.size.width,self.bounds.size.height,bottom,(int)i);self.buttons[i].frame=CGRectMake(r.x,r.y,r.width,r.height);}UIButton *settings=self.buttons[1];self.badge.frame=CGRectMake(settings.bounds.size.width/2+7,MAX(0,settings.bounds.size.height/2-19),16,16);}
@end
@interface LabShellController ()
@property(nonatomic,strong) LabTabChrome *tabChrome;
@end
@implementation LabShellController
- (void)setSelectedIndex:(NSUInteger)selectedIndex{[super setSelectedIndex:selectedIndex];if(self.isViewLoaded)[self refreshTabs];}
- (void)viewDidLoad{
 [super viewDidLoad];self.delegate=self;self.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;self.view.backgroundColor=Surface();self.tabBar.tintColor=Accent();self.tabBar.unselectedItemTintColor=[UIColor colorWithWhite:0.55 alpha:1];
 UITabBarAppearance *appearance=[UITabBarAppearance new];[appearance configureWithOpaqueBackground];appearance.backgroundEffect=nil;appearance.backgroundColor=[UIColor colorWithRed:23/255.0 green:28/255.0 blue:31/255.0 alpha:1];appearance.shadowColor=UIColor.clearColor;self.tabBar.standardAppearance=appearance;self.tabBar.scrollEdgeAppearance=appearance;
 self.tabChrome=[[LabTabChrome alloc]initWithFrame:self.tabBar.bounds];self.tabChrome.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;[self.tabBar addSubview:self.tabChrome];self.tabBar.accessibilityElements=self.tabChrome.buttons;
 __weak typeof(self) weak=self;self.tabChrome.select=^(NSUInteger index){LabShellController *s=weak;if(!s||index>=s.viewControllers.count)return;if(index==s.selectedIndex&&index==0){if(s.reselectID)s.reselectID();return;}s.selectedIndex=index;[s refreshTabs];};[self refreshTabs];
}
- (void)refreshTabs{[self.tabChrome updateItems:self.tabBar.items selected:self.selectedIndex];}
- (void)applyPageBottomColors:(NSArray<UIColor *> *)colors{self.idBottomColors=colors;}
- (void)viewDidLayoutSubviews{[super viewDidLayoutSubviews];self.tabChrome.frame=self.tabBar.bounds;[self.tabBar bringSubviewToFront:self.tabChrome];[self refreshTabs];}
- (BOOL)tabBarController:(UITabBarController *)tabBarController shouldSelectViewController:(UIViewController *)viewController{if(viewController==self.selectedViewController&&viewController==self.viewControllers.firstObject&&self.reselectID){self.reselectID();return NO;}return YES;}
- (void)tabBarController:(UITabBarController *)tabBarController didSelectViewController:(UIViewController *)viewController{[self refreshTabs];}
- (UIViewController *)childViewControllerForStatusBarStyle{return self.selectedViewController;}
- (UIViewController *)childViewControllerForHomeIndicatorAutoHidden{return nil;}
- (BOOL)prefersHomeIndicatorAutoHidden{return NO;}
@end

NSArray<UIColor *> *LabEdgeColors(UIImage *image) {
    if(!image.CGImage)return nil;uint8_t bytes[16]={0};CGColorSpaceRef space=CGColorSpaceCreateDeviceRGB();
    CGContextRef context=CGBitmapContextCreate(bytes,3,1,8,16,space,kCGImageAlphaPremultipliedLast|kCGBitmapByteOrder32Big);CGColorSpaceRelease(space);if(!context)return nil;
    CGContextSetInterpolationQuality(context,kCGInterpolationLow);CGContextDrawImage(context,CGRectMake(0,0,3,1),image.CGImage);CGContextRelease(context);
    NSMutableArray *colors=[NSMutableArray array];for(int i=0;i<3;i++){CGFloat a=bytes[i*4+3]/255.0;if(a<0.5)return nil;[colors addObject:[UIColor colorWithRed:MIN(1,bytes[i*4]/255.0/a) green:MIN(1,bytes[i*4+1]/255.0/a) blue:MIN(1,bytes[i*4+2]/255.0/a) alpha:1]];}return colors;
}
