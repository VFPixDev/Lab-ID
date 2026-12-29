#import "LabNativeID.h"
#import "LabPolicy.h"
#import "LabLayout.h"
#import <CommonCrypto/CommonHMAC.h>
#import <CoreImage/CoreImage.h>
#import <QuartzCore/QuartzCore.h>
static UIColor *BG(void){return UIColor.blackColor;}
static UIColor *Mint(void){return [UIColor colorWithRed:162/255.0 green:246/255.0 blue:210/255.0 alpha:1];}
static CGRect Frame(LabRect r){return CGRectMake(r.x,r.y,r.width,r.height);}
static UIImage *QR(NSString *value){
 if(!value.length)return nil;
 CIFilter *filter=[CIFilter filterWithName:@"CIQRCodeGenerator"];
 [filter setValue:[value dataUsingEncoding:NSUTF8StringEncoding] forKey:@"inputMessage"];
 [filter setValue:@"M" forKey:@"inputCorrectionLevel"];
 CIImage *code=filter.outputImage;
 if(!code)return nil;
 // Preserve four white modules on every side before the integer scale.
 CIImage *white=[[CIImage imageWithColor:[CIColor colorWithRed:1 green:1 blue:1]]
                  imageByCroppingToRect:CGRectInset(code.extent,-4,-4)];
 CIImage *image=[[code imageByCompositingOverImage:white] imageByApplyingTransform:CGAffineTransformMakeScale(10,10)];
 static CIContext *context;
 static dispatch_once_t once;
 dispatch_once(&once,^{context=[CIContext contextWithOptions:nil];});
 CGImageRef cg=[context createCGImage:image fromRect:image.extent];
 if(!cg)return nil;
 UIImage *result=[UIImage imageWithCGImage:cg];
 CGImageRelease(cg);
 return result;
}

// Fixed-size symbol tiles avoid UIButtonConfiguration's variable glyph metrics.
@interface LabDocumentShortcut : UIControl
@property(nonatomic,strong) UIView *tile;
@property(nonatomic,strong) UIImageView *symbol;
@property(nonatomic,strong) UILabel *caption;
- (instancetype)initWithIcon:(NSString *)icon title:(NSString *)title;
@end
@implementation LabDocumentShortcut
- (instancetype)initWithIcon:(NSString *)icon title:(NSString *)title{
 if((self=[super init])){
  self.isAccessibilityElement=YES;self.accessibilityLabel=title;self.accessibilityTraits=UIAccessibilityTraitButton;
  self.tile=[UIView new];self.tile.userInteractionEnabled=NO;self.tile.layer.cornerRadius=16;self.tile.backgroundColor=UIColor.secondarySystemBackgroundColor;[self addSubview:self.tile];
  UIImageSymbolConfiguration *style=[UIImageSymbolConfiguration configurationWithPointSize:22 weight:UIImageSymbolWeightRegular];self.symbol=[[UIImageView alloc]initWithImage:[UIImage systemImageNamed:icon withConfiguration:style]];self.symbol.contentMode=UIViewContentModeScaleAspectFit;self.symbol.tintColor=Mint();[self.tile addSubview:self.symbol];
  self.caption=[UILabel new];self.caption.text=title;self.caption.textColor=[UIColor colorWithWhite:0.86 alpha:1];self.caption.font=[UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];self.caption.adjustsFontForContentSizeCategory=YES;self.caption.textAlignment=NSTextAlignmentCenter;self.caption.numberOfLines=0;self.caption.isAccessibilityElement=NO;[self addSubview:self.caption];
 }return self;
}
- (void)layoutSubviews{[super layoutSubviews];CGFloat side=MIN(52,MAX(44,self.bounds.size.width-12));self.tile.frame=CGRectMake((self.bounds.size.width-side)/2,0,side,side);self.symbol.frame=CGRectMake((side-24)/2,(side-24)/2,24,24);self.caption.frame=CGRectMake(0,side+8,self.bounds.size.width,MAX(0,self.bounds.size.height-side-8));}
- (void)setHighlighted:(BOOL)highlighted{[super setHighlighted:highlighted];self.tile.backgroundColor=highlighted?[Mint() colorWithAlphaComponent:0.18]:UIColor.secondarySystemBackgroundColor;}
@end
@interface LabNativeIDController ()
@property(nonatomic,strong) LabCore *core;
@property(nonatomic,copy) void(^openOriginal)(NSString *);
@property(nonatomic,strong) UIImageView *photo,*qr;
@property(nonatomic,strong) UILabel *status,*name,*subtitle,*refreshLabel;
@property(nonatomic,strong) UIView *panel;
@property(nonatomic,strong) CAGradientLayer *gradient;
@property(nonatomic,strong) UIButton *unlock,*photoButton,*originalButton,*pinButton;
@property(nonatomic,strong) UIStackView *statusPanel;
@property(nonatomic,strong) UIView *stage,*documents,*card,*identity;
@property(nonatomic,strong) NSArray<LabDocumentShortcut *> *shortcuts;
@property(nonatomic,strong) UIScrollView *scroll;
@property(nonatomic,strong) UIRefreshControl *refreshControl;
@property(nonatomic,strong) UIActivityIndicatorView *activity;
@property(nonatomic,strong) NSTimer *timer,*expiry;
@property(nonatomic) NSTimeInterval qrIssued,refreshAt,openingAt;
@property(nonatomic,copy) NSString *idToken;
@property(nonatomic) BOOL working,visible,qrPaused,boosted,pinPending;
@property(nonatomic) CGFloat oldBrightness;
@property(nonatomic) NSUInteger generation;
@end
@implementation LabNativeIDController
- (instancetype)initWithCore:(LabCore *)core openOriginal:(void(^)(NSString *))open{if((self=[super init])){self.core=core;self.openOriginal=open;}return self;}
- (UIButton *)button:(NSString *)text action:(SEL)action{
 UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];[b setTitle:text forState:UIControlStateNormal];b.titleLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];b.titleLabel.adjustsFontForContentSizeCategory=YES;b.titleLabel.numberOfLines=0;b.titleLabel.textAlignment=NSTextAlignmentCenter;b.layer.cornerRadius=16;
 NSLayoutConstraint *height=[b.heightAnchor constraintGreaterThanOrEqualToConstant:48];height.priority=999;height.active=YES;[b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];return b;
}
- (void)viewDidLoad{
 [super viewDidLoad];self.view.backgroundColor=BG();self.view.tintColor=Mint();
 self.scroll=[UIScrollView new];self.scroll.alwaysBounceVertical=YES;self.scroll.showsVerticalScrollIndicator=NO;self.scroll.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;[self.view addSubview:self.scroll];self.stage=[UIView new];[self.scroll addSubview:self.stage];
 self.refreshControl=[UIRefreshControl new];self.refreshControl.tintColor=Mint();[self.refreshControl addTarget:self action:@selector(pullRefresh) forControlEvents:UIControlEventValueChanged];self.scroll.refreshControl=self.refreshControl;
 self.panel=[UIView new];
 self.panel.userInteractionEnabled=NO;
 self.panel.hidden=YES;
 self.panel.clipsToBounds=YES;
 self.panel.layer.cornerRadius=30;
 self.panel.layer.cornerCurve=kCACornerCurveContinuous;
 self.panel.layer.borderWidth=1;
 self.panel.layer.borderColor=[Mint() colorWithAlphaComponent:0.20].CGColor;
 self.gradient=[CAGradientLayer layer];
 self.gradient.startPoint=CGPointMake(1,0);
 self.gradient.endPoint=CGPointMake(0.35,0.82);
 self.gradient.colors=@[(id)[UIColor colorWithRed:0.22 green:0.42 blue:0.35 alpha:1].CGColor,
                        (id)[UIColor colorWithRed:0.08 green:0.24 blue:0.21 alpha:1].CGColor,
                        (id)[UIColor colorWithRed:0.063 green:0.106 blue:0.094 alpha:1].CGColor];
 [self.panel.layer addSublayer:self.gradient];
 [self.stage addSubview:self.panel];
 self.refreshLabel=[UILabel new];
 self.refreshLabel.text=@"↻  Автообновление QR";
 self.refreshLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote];
 self.refreshLabel.adjustsFontForContentSizeCategory=YES;
 self.refreshLabel.textColor=[UIColor colorWithWhite:0.85 alpha:1];
 self.refreshLabel.textAlignment=NSTextAlignmentCenter;
 self.refreshLabel.numberOfLines=0;
 self.refreshLabel.hidden=YES;
 [self.stage addSubview:self.refreshLabel];
 self.identity=[UIView new];self.identity.hidden=YES;[self.stage addSubview:self.identity];self.photo=[UIImageView new];self.photo.contentMode=UIViewContentModeScaleAspectFill;self.photo.clipsToBounds=YES;self.photo.layer.cornerRadius=16;self.photo.backgroundColor=[UIColor colorWithWhite:1 alpha:0.06];self.photo.accessibilityLabel=@"Фото владельца ID";self.photo.isAccessibilityElement=YES;[self.identity addSubview:self.photo];self.name=[UILabel new];self.name.font=[UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];self.name.adjustsFontForContentSizeCategory=YES;self.name.textColor=UIColor.labelColor;self.name.numberOfLines=0;[self.identity addSubview:self.name];
 self.subtitle=[UILabel new];
 self.subtitle.font=[UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
 self.subtitle.adjustsFontForContentSizeCategory=YES;
 self.subtitle.textColor=[UIColor colorWithWhite:0.83 alpha:1];
 self.subtitle.numberOfLines=0;
 self.subtitle.text=@"Цифровой ID";
 [self.identity addSubview:self.subtitle];
 self.photoButton=[UIButton buttonWithType:UIButtonTypeCustom];[self.photoButton setImage:[UIImage systemImageNamed:@"camera" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:24 weight:UIImageSymbolWeightRegular]] forState:UIControlStateNormal];self.photoButton.tintColor=Mint();self.photoButton.layer.cornerRadius=18;self.photoButton.accessibilityLabel=@"Добавить фото через Госуслуги";[self.photoButton addTarget:self action:@selector(photoTapped) forControlEvents:UIControlEventTouchUpInside];self.photoButton.backgroundColor=[UIColor colorWithWhite:1 alpha:0.06];self.photoButton.hidden=YES;[self.stage addSubview:self.photoButton];
 self.card=[UIView new];self.card.backgroundColor=UIColor.whiteColor;self.card.layer.cornerRadius=20;self.card.clipsToBounds=YES;self.card.hidden=YES;[self.stage addSubview:self.card];self.qr=[UIImageView new];self.qr.contentMode=UIViewContentModeScaleAspectFit;self.qr.backgroundColor=UIColor.whiteColor;self.qr.layer.magnificationFilter=kCAFilterNearest;self.qr.layer.minificationFilter=kCAFilterNearest;self.qr.accessibilityLabel=@"QR Цифрового ID";self.qr.isAccessibilityElement=YES;[self.card addSubview:self.qr];
 self.documents=[UIView new];self.documents.hidden=YES;[self.stage addSubview:self.documents];NSMutableArray *shortcuts=[NSMutableArray array];NSArray *icons=@[@"person.text.rectangle",@"checkmark.shield",@"cross",@"arrow.right"],*titles=@[@"Паспорт",@"СНИЛС",@"ОМС",@"Все"];
 for(NSUInteger i=0;i<4;i++){LabDocumentShortcut *b=[[LabDocumentShortcut alloc]initWithIcon:icons[i] title:titles[i]];b.tag=i;[b addTarget:self action:@selector(document:) forControlEvents:UIControlEventTouchUpInside];[self.documents addSubview:b];[shortcuts addObject:b];}self.shortcuts=shortcuts;
 self.activity=[[UIActivityIndicatorView alloc]initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];self.activity.hidesWhenStopped=YES;self.activity.hidden=YES;
 self.status=[UILabel new];self.status.font=[UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];self.status.adjustsFontForContentSizeCategory=YES;self.status.textColor=UIColor.secondaryLabelColor;self.status.numberOfLines=0;self.status.textAlignment=NSTextAlignmentCenter;self.status.text=@"Открываем ваш ID";
 self.unlock=[self button:@"Повторить" action:@selector(refresh)];self.unlock.backgroundColor=[UIColor colorWithWhite:1 alpha:0.06];self.unlock.hidden=YES;
 self.originalButton=[self button:@"Оригинальная страница MAX" action:@selector(original)];self.originalButton.titleLabel.font=[UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
 self.pinButton=[self button:@"Ввести ПИН" action:@selector(openWithPIN)];self.pinButton.hidden=YES;
 self.statusPanel=[[UIStackView alloc]initWithArrangedSubviews:@[self.activity,self.status,self.unlock,self.pinButton,self.originalButton]];self.statusPanel.axis=UILayoutConstraintAxisVertical;self.statusPanel.spacing=16;[self.stage addSubview:self.statusPanel];
 [[NSNotificationCenter defaultCenter]addObserver:self selector:@selector(textSizeChanged:) name:UIContentSizeCategoryDidChangeNotification object:nil];
}
- (void)textSizeChanged:(NSNotification *)notification{[self.view setNeedsLayout];}
- (void)viewDidLayoutSubviews{
 [super viewDidLayoutSubviews];CGRect safe=self.view.safeAreaLayoutGuide.layoutFrame;self.scroll.frame=safe;CGFloat width=safe.size.width,height=safe.size.height;if(width<=0||height<=0)return;
 // The navigation controller owns the system margins, including wider iPhones.
 CGFloat margin=self.parentViewController.view.layoutMargins.left;
 LabIDLayout probe=LabIDLayoutMake(width,height,84,64,20);
 LabAlignCard(&probe,width,margin);
 CGFloat column=MAX(1,probe.documents.width/4),caption=16;
 for(LabDocumentShortcut *b in self.shortcuts){
  caption=MAX(caption,[b.caption sizeThatFits:CGSizeMake(column,CGFLOAT_MAX)].height);
 }
 CGFloat docsHeight=64+ceil(caption);
 CGFloat nameWidth=MAX(1,probe.header.width-80);
 CGFloat nameHeight=self.name.hidden?0:ceil([self.name sizeThatFits:CGSizeMake(nameWidth,CGFLOAT_MAX)].height)+4;
 CGFloat subtitleHeight=ceil([self.subtitle sizeThatFits:CGSizeMake(nameWidth,CGFLOAT_MAX)].height);
 CGFloat footerHeight=ceil([self.refreshLabel sizeThatFits:CGSizeMake(probe.footer.width,CGFLOAT_MAX)].height);
 LabIDLayout layout=LabIDLayoutMake(width,height,docsHeight,nameHeight+subtitleHeight,footerHeight);
 LabAlignCard(&layout,width,margin);
 BOOL dashboard=!self.identity.hidden||!self.card.hidden||!self.documents.hidden;
 self.panel.hidden=!dashboard;
 self.panel.frame=Frame(layout.panel);
 [CATransaction begin];
 [CATransaction setDisableActions:YES];
 self.gradient.frame=self.panel.bounds;
 [CATransaction commit];
 self.refreshLabel.hidden=self.card.hidden;
 self.refreshLabel.frame=Frame(layout.footer);
 self.identity.frame=Frame(layout.header);
 self.photo.frame=CGRectMake(0,layout.photo.y-layout.header.y,layout.photo.width,layout.photo.height);
 CGFloat textX=layout.photo.width+16,textY=(layout.header.height-nameHeight-subtitleHeight)/2;
 CGFloat textWidth=MAX(1,layout.header.width-textX);
 self.name.frame=CGRectMake(textX,textY,textWidth,nameHeight);
 self.subtitle.frame=CGRectMake(textX,textY+nameHeight,textWidth,subtitleHeight);
 self.photoButton.frame=Frame(layout.photo);
 self.card.frame=Frame(layout.qr);
 self.qr.frame=self.card.bounds;
 self.documents.frame=Frame(layout.documents);
 CGFloat itemWidth=self.documents.bounds.size.width/4;for(NSUInteger i=0;i<self.shortcuts.count;i++)self.shortcuts[i].frame=CGRectMake(itemWidth*i,0,itemWidth,docsHeight);
 CGFloat panelWidth=dashboard?layout.qr.width:MIN(360,MAX(0,width-48));CGSize panelSize=[self.statusPanel systemLayoutSizeFittingSize:CGSizeMake(panelWidth,UILayoutFittingCompressedSize.height) withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];CGFloat panelHeight=MAX(80,ceil(panelSize.height));
 CGFloat contentHeight=dashboard?layout.contentHeight:MAX(height,panelHeight+48);CGFloat center=contentHeight/2;
 CGFloat panelY=dashboard?layout.qr.y+MAX(0,(layout.qr.height-panelHeight)/2):MAX(24,center-panelHeight/2);
 self.statusPanel.frame=CGRectMake((width-panelWidth)/2,panelY,panelWidth,panelHeight);
 if(dashboard&&!self.statusPanel.hidden&&panelY+panelHeight+24>self.documents.frame.origin.y){CGRect frame=self.documents.frame;frame.origin.y=panelY+panelHeight+24;self.documents.frame=frame;contentHeight=MAX(contentHeight,CGRectGetMaxY(frame)+24);}
 self.stage.frame=CGRectMake(0,0,width,contentHeight);self.scroll.contentSize=self.stage.bounds.size;
}
- (void)conceal{[self restoreBrightness];}
- (void)resumeDisplay{
 if(self.pinPending&&self.visible){[self pinPrompt];return;}
 [self tick];
}
- (void)restoreBrightness{if(self.boosted){UIScreen.mainScreen.brightness=self.oldBrightness;self.boosted=NO;}}
- (void)updateBrightness{BOOL enabled=!self.core.preferences[@"brightness"]||[self.core.preferences[@"brightness"]boolValue];BOOL show=self.visible&&self.view.window&&self.tabBarController.selectedIndex==0&&UIApplication.sharedApplication.applicationState==UIApplicationStateActive&&self.qr.image&&LabQRIsFresh(self.qrIssued,LabElapsedNow());if(enabled&&show){if(!self.boosted){self.oldBrightness=UIScreen.mainScreen.brightness;self.boosted=YES;UIScreen.mainScreen.brightness=1;}}else[self restoreBrightness];}
- (void)pullRefresh{if(self.working||self.presentedViewController){[self.refreshControl endRefreshing];return;}[self.core log:@"native.card_refresh" fields:@{@"source":@"pull"}];[self refresh];}
- (void)returnHome{[self.scroll setContentOffset:CGPointZero animated:YES];if(!self.working&&!self.presentedViewController&&(!self.qr.image||!LabQRIsFresh(self.qrIssued,LabElapsedNow())))[self refresh];}
- (void)showLoading{self.pinButton.hidden=YES;[self.originalButton setTitle:@"Оригинальная страница MAX" forState:UIControlStateNormal];self.originalButton.backgroundColor=UIColor.clearColor;[self.originalButton setTitleColor:Mint() forState:UIControlStateNormal];self.originalButton.accessibilityHint=nil;self.statusPanel.hidden=NO;self.card.hidden=YES;self.identity.hidden=YES;self.unlock.hidden=YES;self.photoButton.hidden=YES;self.documents.hidden=YES;self.originalButton.hidden=NO;self.activity.hidden=NO;[self.activity startAnimating];[self.view setNeedsLayout];}
- (void)viewDidAppear:(BOOL)animated{[super viewDidAppear:animated];self.visible=YES;[self startTimer];if(!self.idToken&&!self.working)[self refresh];else{self.qrPaused=NO;if(!self.qr.image)self.refreshAt=0;[self tick];}[self updateBrightness];}
- (void)viewWillDisappear:(BOOL)animated{[super viewWillDisappear:animated];self.generation++;self.pinPending=NO;self.working=NO;self.visible=NO;[self.timer invalidate];self.timer=nil;[self.refreshControl endRefreshing];[self clearQR:@"Вернитесь к ID, чтобы обновить QR"];}
- (void)startTimer{
 if(self.timer)return;
 __weak typeof(self) weak=self;
 self.timer=[NSTimer timerWithTimeInterval:1 repeats:YES block:^(NSTimer *t){[weak tick];}];
 [NSRunLoop.mainRunLoop addTimer:self.timer forMode:NSRunLoopCommonModes];
}
// The display limit runs from dispatch of the request, never from receipt.
// In particular, dragging the screen must not suspend QR expiry.
- (void)expireQRAtDeadline{
 [self.expiry invalidate];self.expiry=nil;
 NSTimeInterval now=LabElapsedNow();
 if(!LabQRIsFresh(self.qrIssued,now)){[self clearQR:@"Обновляем QR…"];return;}
 __weak typeof(self) weak=self;
 self.expiry=[NSTimer timerWithTimeInterval:self.qrIssued+LabQRDisplayLimit-now repeats:NO block:^(NSTimer *timer){
  if(weak.expiry==timer)[weak expireQRAtDeadline];
 }];
 [NSRunLoop.mainRunLoop addTimer:self.expiry forMode:NSRunLoopCommonModes];
}
- (void)clearQR:(NSString *)text{[self.expiry invalidate];self.expiry=nil;self.qr.image=nil;self.qrIssued=0;self.card.hidden=YES;self.status.text=text;self.statusPanel.hidden=NO;[self.view setNeedsLayout];[self restoreBrightness];}
- (void)suspend{if([self.presentedViewController isKindOfClass:UIAlertController.class]){for(UITextField *field in [(UIAlertController *)self.presentedViewController textFields])field.text=@"";[self dismissViewControllerAnimated:NO completion:nil];}self.photo.image=nil;self.name.text=nil;self.name.accessibilityLabel=nil;self.photoButton.hidden=YES;self.documents.hidden=YES;self.identity.hidden=YES;self.generation++;self.pinPending=NO;self.working=NO;self.idToken=nil;self.refreshAt=0;self.visible=NO;[self.timer invalidate];self.timer=nil;[self.refreshControl endRefreshing];[self clearQR:@"Откройте ID после возвращения"];}
- (void)showSetup:(BOOL)missingLocal{
 self.idToken=nil;[self.refreshControl endRefreshing];[self showLoading];self.working=NO;[self.activity stopAnimating];self.activity.hidden=YES;self.unlock.hidden=YES;self.originalButton.hidden=NO;[self.originalButton setTitle:@"Настроить в MAX" forState:UIControlStateNormal];self.originalButton.backgroundColor=Mint();[self.originalButton setTitleColor:BG() forState:UIControlStateNormal];
 self.status.text=missingLocal?@"Завершите настройку ID на этом устройстве\n\nВход в MAX сохранён. Для нативного QR не хватает локальной настройки защиты. Откройте оригинальный ID и следуйте его подсказкам.":@"Проверьте привязку ID\n\nЛокальная настройка не соответствует профилю MAX. Откройте оригинальный ID для проверки. Повторная загрузка это не исправит.";
 self.originalButton.accessibilityHint=@"Откроет оригинальную страницу ID. Профиль автоматически не удаляется.";[self.view setNeedsLayout];[self.core log:@"native.card_setup_required" fields:@{@"reason":missingLocal?@"local_binding_missing":@"binding_mismatch"}];
}
- (void)refresh{[self refreshWithPIN:NO];}
- (void)openWithPIN{[self refreshWithPIN:YES];}
- (void)refreshWithPIN:(BOOL)manualPIN{if(self.working||self.presentedViewController||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;self.visible=YES;self.qrPaused=NO;self.openingAt=LabElapsedNow();[self startTimer];[self clearQR:@"Подключаемся к MAX…"];[self showLoading];self.working=YES;NSUInteger generation=++self.generation;
 [self.core launch:nil reply:^(id v,NSString *error){if(generation!=self.generation)return;if(error){
  NSString *message=LabSessionMessage(error);
  if(!message&&[error isEqual:@"storage_failed"])message=@"Не удалось сохранить вход. Разблокируйте устройство и повторите попытку.";
  if(!message&&[@[@"max_timeout",@"max_disconnected",@"max_connection_failed",@"max_not_connected",@"max_send_failed"]containsObject:error])
   message=@"Нет соединения с MAX. Повторите открытие.";
  [self fail:message?:@"MAX не открыл Цифровой ID. Повторите позже или поделитесь отчётом из настроек." reason:LabSafeError(error)];
  return;
 }if(self.launched)self.launched();[self.core api:[NSURL URLWithString:@"https://ext-api.max.ru/v3.1/digital-id/security-status"] method:@"GET" body:nil reply:^(id response,NSString *e){if(generation!=self.generation)return;NSDictionary *data=LabIDResponse(response);id rawStamp=self.core.record[@"storage"][@"secure"][@"creation_timestamp::digitalId"];id stamp=LabStoredValue(rawStamp);[self.core log:@"native.card_security" fields:@{@"hasLocalStamp":@(stamp!=nil),@"deviceMatches":@([data[@"device_id"]isEqual:self.core.record[@"deviceId"]]),@"stampMatches":@([stamp isEqual:data[@"timestamp"]]),@"hasAttempts":@([data[@"attempts_left"]isKindOfClass:NSNumber.class])}];if(e||!data||(data[@"attempts_left"]&&data[@"attempts_left"]!=NSNull.null&&![data[@"attempts_left"]isKindOfClass:NSNumber.class])||(data[@"cooldown"]&&data[@"cooldown"]!=NSNull.null&&![data[@"cooldown"]isKindOfClass:NSNumber.class])){[self fail:@"Не удалось проверить защиту ID. Повторите попытку."];return;}NSString *readiness=LabProfileReadiness(data,self.core.record[@"deviceId"],stamp);if(![readiness isEqual:@"ready"]){[self showSetup:[readiness isEqual:@"setup_required"]];return;}if(([data[@"attempts_left"]isKindOfClass:NSNumber.class]&&[data[@"attempts_left"]integerValue]<=0)||(data[@"cooldown"]!=NSNull.null&&[data[@"cooldown"]doubleValue]>0)){[self fail:@"Попытки ПИН временно ограничены MAX. Откройте оригинал."];return;}if(manualPIN){self.working=NO;[self pinPrompt];return;}[self authenticate:generation];}];}];
}
- (void)authenticate:(NSUInteger)generation {
 if(self.idToken){[self authorize:self.idToken generation:generation enroll:NO];return;}
 if(![[self.core biometryInfo][@"tokenSaved"]boolValue]){
  self.working=NO;[self pinPrompt];return;
 }
 [self.core biometry:@"WebAppBiometryRequestAuth" args:@{} reply:^(id value,NSString *error){
  if(generation!=self.generation)return;
  NSString *token=[value isKindOfClass:NSDictionary.class]?value[@"token"]:nil;
  if(error||!token.length){
   if([error isEqual:@"biometry_token_not_found"]){self.working=NO;[self pinPrompt];return;}
   [self fail:@"Биометрия не подтверждена. Повторите проверку или введите ПИН." reason:@"biometry_denied"];
   self.pinButton.hidden=NO;return;
  }
  [self authorize:token generation:generation enroll:NO];
 }];
}
- (void)pinPrompt {
 if(!self.visible||self.presentedViewController)return;
 self.pinPending=UIApplication.sharedApplication.applicationState!=UIApplicationStateActive;
 if(self.pinPending)return;
 id salt=LabStoredValue(self.core.record[@"storage"][@"secure"][@"pin_salt::digitalId"]);
 if(![salt isKindOfClass:NSString.class]||![salt length]){[self showSetup:YES];return;}
 [self.activity stopAnimating];[self.refreshControl endRefreshing];self.statusPanel.hidden=YES;
 NSDictionary *info=[self.core biometryInfo];
 NSString *sensor=[info[@"type"]isEqual:@"face"]?@"Face ID":[info[@"type"]isEqual:@"fingerprint"]?@"Touch ID":nil;
 if(![info[@"available"]boolValue])sensor=nil;
 NSString *detail=sensor?[NSString stringWithFormat:@"Введите ПИН из MAX. Для быстрого открытия карточки можно включить %@.",sensor]:@"Введите 4 цифры, которые вы задали для Цифрового ID в MAX.";
 UIAlertController *alert=[UIAlertController alertControllerWithTitle:@"ПИН Цифрового ID" message:detail preferredStyle:UIAlertControllerStyleAlert];
 [alert addTextFieldWithConfigurationHandler:^(UITextField *field){
  field.secureTextEntry=YES;field.keyboardType=UIKeyboardTypeNumberPad;field.placeholder=@"4 цифры";
  field.textAlignment=NSTextAlignmentCenter;field.textContentType=nil;field.accessibilityLabel=@"ПИН Цифрового ID";
 }];
 UITextField *field=alert.textFields.firstObject;
 NSUInteger generation=self.generation;
 void (^submit)(BOOL)=^(BOOL enroll){
  NSString *pin=field.text?:@"";field.text=@"";
  if(generation!=self.generation||!self.visible)return;
  if(pin.length!=4||[pin rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet].location!=NSNotFound){
   [self fail:@"Введите ПИН из 4 цифр."];return;
  }
  NSData *key=[salt dataUsingEncoding:NSUTF8StringEncoding],*input=[pin dataUsingEncoding:NSUTF8StringEncoding];
  uint8_t mac[32];CCHmac(kCCHmacAlgSHA256,key.bytes,key.length,input.bytes,input.length,mac);
  NSMutableString *token=[NSMutableString stringWithString:@"v.3.1:"];
  for(int i=0;i<32;i++)[token appendFormat:@"%02x",mac[i]];
  self.working=YES;self.status.text=@"Проверяем ПИН…";[self showLoading];self.originalButton.hidden=YES;
  [self authorize:token generation:++self.generation enroll:enroll];
 };
 if(sensor){
  NSString *title=[@"Включить " stringByAppendingString:sensor];
  [alert addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){submit(YES);}]];
 }
 [alert addAction:[UIAlertAction actionWithTitle:sensor?@"Открыть один раз":@"Открыть" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action){submit(NO);}]];
 [alert addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action){
  field.text=@"";if(generation==self.generation)[self fail:@"Доступ не подтверждён. Можно повторить открытие."];
 }]];
 [self presentViewController:alert animated:YES completion:nil];
}
- (void)authorize:(NSString *)token generation:(NSUInteger)generation enroll:(BOOL)enroll {
 NSString *binding=[self.core loginBinding];
 [self.core api:[NSURL URLWithString:@"https://ext-api.max.ru/v3.1/digital-id/authorization"] method:@"POST" body:LabJSON(@{@"token":token}) reply:^(id response,NSString *error){
  if(generation!=self.generation)return;
  if(error||![binding isEqual:[self.core loginBinding]]||!LabAuthorizationGranted(response)){
   [self fail:@"MAX не подтвердил доступ к ID. Проверьте ПИН или откройте оригинал."];
   self.pinButton.hidden=![[self.core biometryInfo][@"tokenSaved"]boolValue];return;
  }
  void (^openCard)(BOOL)=^(BOOL enrolled){
   if(generation!=self.generation||![binding isEqual:[self.core loginBinding]])return;
   self.refreshLabel.text=enroll&&!enrolled?@"Биометрия не сохранена. Доступ открыт на этот раз.":@"↻  Автообновление QR";
   self.idToken=token;self.working=NO;self.refreshAt=0;[self fetchQR];[self loadPhoto];
  };
  if(!enroll){openCard(NO);return;}
  if(UIApplication.sharedApplication.applicationState!=UIApplicationStateActive){openCard(NO);return;}
  // Enrolment requires its own live biometric check, never a previous write grant.
  [self.core cancelBiometry];self.status.text=@"Подтвердите биометрию";
  [self.core biometry:@"WebAppBiometryUpdateToken" args:@{@"token":token} reply:^(id value,NSString *failure){
   openCard(!failure&&[value[@"status"]isEqual:@"updated"]);
  }];
 }];
}
- (void)loadPhoto{
 id raw=LabStoredValue(self.core.record[@"storage"][@"web"][@"photo::digitalId"]);
 NSString *photo=[raw isKindOfClass:NSString.class]?raw:@"";NSRange base64=[photo rangeOfString:@"base64,"];if(base64.location!=NSNotFound)photo=[photo substringFromIndex:base64.location+7];NSData *bytes=photo.length<3*1024*1024?[[NSData alloc]initWithBase64EncodedString:photo options:0]:nil;UIImage *image=bytes?[UIImage imageWithData:bytes]:nil;self.photo.image=image;self.photo.hidden=image==nil;self.photoButton.hidden=image!=nil;NSString *name=LabMAXAccountName(self.core.signedData);self.name.text=name;self.name.hidden=!name.length;self.name.accessibilityLabel=name.length?[@"Имя аккаунта MAX: " stringByAppendingString:name]:nil;self.identity.hidden=NO;
 [self.core log:@"native.card_photo" fields:@{@"available":@(image!=nil)}];
}

- (void)fail:(NSString *)text{
 [self fail:text reason:[@{@"Нет соединения с MAX. Повторите открытие.":@"network_failed",@"Не удалось проверить защиту ID. Повторите попытку.":@"security_response_invalid",@"Откройте оригинал: нужно проверить привязку ID на этом устройстве.":@"profile_binding_mismatch",@"Попытки ПИН временно ограничены MAX. Откройте оригинал.":@"cooldown",@"Сначала откройте оригинальный ID и введите его ПИН-код.":@"pin_salt_missing",@"MAX не подтвердил доступ к ID. Проверьте ПИН или откройте оригинал.":@"authorization_failed"}objectForKey:text]?:@"local_input_or_cancel"];
}
- (void)fail:(NSString *)text reason:(NSString *)reason{self.idToken=nil;self.pinPending=NO;[self.refreshControl endRefreshing];self.identity.hidden=YES;self.photoButton.hidden=YES;self.photo.image=nil;self.working=NO;[self.activity stopAnimating];self.activity.hidden=YES;self.originalButton.hidden=NO;[self clearQR:text];self.unlock.hidden=NO;[self.unlock setTitle:@"Повторить открытие" forState:UIControlStateNormal];[self.view setNeedsLayout];[self.core log:@"native.card_failed" fields:@{@"status":@"failed",@"reason":reason}];}
- (void)tick{if(!self.visible||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;if(self.qrIssued&&!LabQRIsFresh(self.qrIssued,LabElapsedNow()))[self clearQR:@"Обновляем QR…"];[self updateBrightness];if(self.idToken&&!self.qrPaused&&!self.working&&(!self.refreshAt||self.refreshAt<=LabElapsedNow()))[self fetchQR];}
- (void)fetchQR{if(self.working||!self.idToken||UIApplication.sharedApplication.applicationState!=UIApplicationStateActive)return;self.working=YES;NSUInteger generation=self.generation;NSTimeInterval began=LabElapsedNow();self.refreshAt=began+10;[self.core api:[NSURL URLWithString:@"https://ext-api.max.ru/v3.1/digital-id/user-qr"] method:@"POST" body:LabJSON(@{@"token":self.idToken}) reply:^(id response,NSString *error){if(generation!=self.generation)return;self.working=NO;[self.refreshControl endRefreshing];NSString *code=error?nil:LabNativeQR(response);if(!code||!LabQRIsFresh(began,LabElapsedNow())){self.qrPaused=YES;self.refreshAt=LabElapsedNow()+15;[self clearQR:@"QR недоступен. Проверьте сеть или откройте оригинал."];self.unlock.hidden=NO;self.originalButton.hidden=NO;[self.activity stopAnimating];self.activity.hidden=YES;[self.view setNeedsLayout];[self.core log:@"native.card_qr" fields:@{@"status":@"failed"}];return;}UIImage *generated=QR(code);if(!generated||!LabQRIsFresh(began,LabElapsedNow())){self.qrPaused=YES;[self fail:@"Не удалось отобразить ответ MAX. Откройте оригинальный ID."];self.refreshAt=LabElapsedNow()+15;return;}if(self.openingAt>0){
  [self.core log:@"native.card_first_qr" fields:@{@"elapsedMs":@((NSInteger)((LabElapsedNow()-self.openingAt)*1000))}];
  self.openingAt=0;
 }
 self.qr.image=generated;self.qrIssued=began;self.card.hidden=NO;self.identity.hidden=NO;self.documents.hidden=NO;[self.refreshControl endRefreshing];[self.activity stopAnimating];self.activity.hidden=YES;self.originalButton.hidden=YES;[self.view setNeedsLayout];self.status.text=nil;self.statusPanel.hidden=YES;[self expireQRAtDeadline];[self updateBrightness];self.unlock.hidden=YES;[self.core log:@"native.card_qr" fields:@{@"status":@"success",@"elapsedMs":@((NSInteger)((LabElapsedNow()-began)*1000))}];}];}
- (void)photoTapped{if(self.presentedViewController)return;UIAlertController *sheet=[UIAlertController alertControllerWithTitle:@"Фото ID" message:@"Создание и подтверждение фото проходит в приложении Госуслуг. Если оно уже есть, сначала проверьте оригинальный ID." preferredStyle:UIAlertControllerStyleActionSheet];[sheet addAction:[UIAlertAction actionWithTitle:@"Открыть Госуслуги" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a){if(self.createPhoto)self.createPhoto();}]];[sheet addAction:[UIAlertAction actionWithTitle:@"Проверить оригинальный ID" style:UIAlertActionStyleDefault handler:^(UIAlertAction *a){[self original];}]];[sheet addAction:[UIAlertAction actionWithTitle:@"Отмена" style:UIAlertActionStyleCancel handler:nil]];sheet.popoverPresentationController.sourceView=self.photoButton;sheet.popoverPresentationController.sourceRect=self.photoButton.bounds;[self presentViewController:sheet animated:YES completion:nil];}
- (void)original{if(self.openOriginal)self.openOriginal(@"/home");}
- (void)document:(UIControl *)button{NSArray *paths=@[@"/document/passport/self",@"/document/snils/self",@"/document/oms/self",@"/documents"];if(self.openOriginal)self.openOriginal(paths[button.tag]);}
- (void)dealloc{[[NSNotificationCenter defaultCenter]removeObserver:self];[self.expiry invalidate];[self.timer invalidate];[self restoreBrightness];}
@end
