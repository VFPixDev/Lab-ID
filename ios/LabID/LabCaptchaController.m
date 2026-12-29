#import "LabCaptchaController.h"
#import "LabPhoneFlow.h"
#import <WebKit/WebKit.h>

static NSString *const ResultEvent=@"VKCaptchaGetResult";
static NSString *const CloseEvent=@"VKCaptchaCloseCaptcha";
static NSString *const UserCloseEvent=@"VKCaptchaUserClose";
static NSString *const ExpiredEvent=@"VKCaptchaTokenExpired";

@interface LabCaptchaController () <WKScriptMessageHandler, WKNavigationDelegate>
@property(nonatomic,strong) WKWebView *browser;
@property(nonatomic,strong) NSURL *expected;
@property(nonatomic,copy) void (^completion)(NSString *,NSString *);
@property(nonatomic) BOOL started,accepted,committed;
@property(nonatomic,strong) UIActivityIndicatorView *spinner;
@end

@implementation LabCaptchaController
- (instancetype)initWithURL:(NSURL *)url completion:(void (^)(NSString *,NSString *))completion {
    if(!LabCaptchaURL(url.absoluteString)||!completion)return nil;
    if((self=[super init])){self.expected=url;self.completion=completion;}
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    if(!self.completion)return;
    self.title=@"Проверка · id.vk.ru";
    self.navigationItem.leftBarButtonItem=[[UIBarButtonItem alloc]initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    self.view.backgroundColor=UIColor.blackColor;
    WKWebViewConfiguration *config=WKWebViewConfiguration.new;
    config.websiteDataStore=WKWebsiteDataStore.nonPersistentDataStore;
    config.preferences.javaScriptCanOpenWindowsAutomatically=NO;
    // The provider exposes these events directly in its mobile SDK. No ID
    // bridge, scripts, custom headers, UA overrides or shared website data.
    for(NSString *name in @[ResultEvent,CloseEvent,UserCloseEvent,ExpiredEvent])
        [config.userContentController addScriptMessageHandler:self name:name];
    self.browser=[[WKWebView alloc]initWithFrame:CGRectZero configuration:config];
    self.browser.navigationDelegate=self;
    self.browser.allowsLinkPreview=NO;
    self.browser.translatesAutoresizingMaskIntoConstraints=NO;
    [self.view addSubview:self.browser];
    self.spinner=[[UIActivityIndicatorView alloc]initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.hidesWhenStopped=YES;[self.spinner startAnimating];
    self.navigationItem.rightBarButtonItem=[[UIBarButtonItem alloc]initWithCustomView:self.spinner];
    UILayoutGuide *safe=self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.browser.topAnchor constraintEqualToAnchor:safe.topAnchor],
        [self.browser.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
        [self.browser.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [self.browser.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor]
    ]];
}
- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if(self.started||!self.completion)return;
    self.started=YES;
    [self.browser loadRequest:[NSURLRequest requestWithURL:self.expected cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:30]];
}
- (void)finish:(NSString *)token error:(NSString *)error {
    void (^done)(NSString *,NSString *)=self.completion;
    if(!done)return;
    self.completion=nil;self.expected=nil;self.committed=NO;
    self.browser.navigationDelegate=nil;
    [self.browser.configuration.userContentController removeAllScriptMessageHandlers];
    [self.browser stopLoading];[self.browser removeFromSuperview];self.browser=nil;
    if(self.navigationController.presentingViewController){
        [self.navigationController dismissViewControllerAnimated:NO completion:^{done(token,error);}];
    }else done(nil,@"captcha_cancelled");
}
- (void)cancel {[self finish:nil error:@"captcha_cancelled"];}
- (void)expire {[self finish:nil error:@"captcha_expired"];}
- (void)fail {[self finish:nil error:@"captcha_unavailable"];}
- (void)webView:(WKWebView *)web decidePolicyForNavigationAction:(WKNavigationAction *)action decisionHandler:(void (^)(WKNavigationActionPolicy))handler {
    BOOL main=action.targetFrame.isMainFrame;
    BOOL allowed=web==self.browser&&main&&!self.accepted&&[action.request.HTTPMethod isEqual:@"GET"]&&
                 [self.expected.absoluteString isEqual:action.request.URL.absoluteString];
    if(allowed)self.accepted=YES;
    handler(allowed?WKNavigationActionPolicyAllow:WKNavigationActionPolicyCancel);
    if(!allowed&&main)[self fail];
}
- (void)webView:(WKWebView *)web decidePolicyForNavigationResponse:(WKNavigationResponse *)response decisionHandler:(void (^)(WKNavigationResponsePolicy))handler {
    NSHTTPURLResponse *http=[response.response isKindOfClass:NSHTTPURLResponse.class]?(NSHTTPURLResponse *)response.response:nil;
    BOOL allowed=web==self.browser&&response.isForMainFrame&&response.canShowMIMEType&&http.statusCode==200&&
        [http.MIMEType.lowercaseString isEqual:@"text/html"]&&[self.expected.absoluteString isEqual:http.URL.absoluteString];
    handler(allowed?WKNavigationResponsePolicyAllow:WKNavigationResponsePolicyCancel);
    if(!allowed&&response.isForMainFrame)[self fail];
}
- (void)webView:(WKWebView *)web didReceiveAuthenticationChallenge:(NSURLAuthenticationChallenge *)challenge
 completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition, NSURLCredential *))handler {
    if([challenge.protectionSpace.authenticationMethod isEqual:NSURLAuthenticationMethodServerTrust]){
        handler(NSURLSessionAuthChallengePerformDefaultHandling,nil);
    }else{
        handler(NSURLSessionAuthChallengeCancelAuthenticationChallenge,nil);
        [self fail];
    }
}
- (void)webView:(WKWebView *)web didCommitNavigation:(WKNavigation *)navigation {
    self.committed=web==self.browser&&self.accepted&&[web.URL.absoluteString isEqual:self.expected.absoluteString];
    if(!self.committed)[self fail];
}
- (void)webView:(WKWebView *)web didFinishNavigation:(WKNavigation *)navigation {[self.spinner stopAnimating];}
- (void)webView:(WKWebView *)web didReceiveServerRedirectForProvisionalNavigation:(WKNavigation *)navigation {[self fail];}
- (void)webView:(WKWebView *)web didFailNavigation:(WKNavigation *)navigation withError:(NSError *)error {[self fail];}
- (void)webView:(WKWebView *)web didFailProvisionalNavigation:(WKNavigation *)navigation withError:(NSError *)error {[self fail];}
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)web {[self fail];}
- (void)userContentController:(WKUserContentController *)controller didReceiveScriptMessage:(WKScriptMessage *)message {
    WKFrameInfo *frame=message.frameInfo;WKSecurityOrigin *origin=frame.securityOrigin;
    if(!self.completion||message.webView!=self.browser||!self.committed||!self.browser.window||
       UIApplication.sharedApplication.applicationState!=UIApplicationStateActive||
       !LabCaptchaFrameAllowed(self.expected,self.browser.URL,frame.request.URL,frame.isMainFrame,origin.protocol,origin.host,origin.port))return;
    if([message.name isEqual:CloseEvent]||[message.name isEqual:UserCloseEvent]){[self cancel];return;}
    if([message.name isEqual:ExpiredEvent]){[self expire];return;}
    if(![message.name isEqual:ResultEvent])return;
    NSString *token=LabCaptchaToken(message.body);
    if(!token){[self fail];return;}
    [self finish:token error:nil];
}
@end
