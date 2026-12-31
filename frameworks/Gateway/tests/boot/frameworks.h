#import <ARKit/ARKit.h>
#import <AVFAudio/AVFAudio.h>
#import <AVFoundation/AVFoundation.h>
#import <AVKit/AVKit.h>
#import <Accessibility/Accessibility.h>
#import <AdServices/AdServices.h>
#import <AppClip/AppClip.h>
#import <AppTrackingTransparency/AppTrackingTransparency.h>
#import <AuthenticationServices/AuthenticationServices.h>
#import <BackgroundTasks/BackgroundTasks.h>
#import <CallKit/CallKit.h>
#import <CarPlay/CarPlay.h>
#import <CloudKit/CloudKit.h>
#import <Contacts/Contacts.h>
#import <CoreData/CoreData.h>
#import <CoreHaptics/CoreHaptics.h>
#import <CoreLocation/CoreLocation.h>
#import <CoreML/CoreML.h>
#import <CoreMotion/CoreMotion.h>
#import <CoreNFC/CoreNFC.h>
#import <CoreSpotlight/CoreSpotlight.h>
#import <DeviceCheck/DeviceCheck.h>
#import <ExposureNotification/ExposureNotification.h>
#import <FileProvider/FileProvider.h>
#import <GameController/GameController.h>
#import <GameplayKit/GameplayKit.h>
#import <HealthKit/HealthKit.h>
#import <HomeKit/HomeKit.h>
#import <Intents/Intents.h>
#import <IntentsUI/IntentsUI.h>
#import <JavaScriptCore/JavaScriptCore.h>
#import <LinkPresentation/LinkPresentation.h>
#import <LocalAuthentication/LocalAuthentication.h>
#import <MLCompute/MLCompute.h>
#import <MapKit/MapKit.h>
#import <MediaPlayer/MediaPlayer.h>
#import <Messages/Messages.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <MetalPerformanceShaders/MetalPerformanceShaders.h>
#import <MetalPerformanceShadersGraph/MetalPerformanceShadersGraph.h>
#import <MetricKit/MetricKit.h>
#import <ModelIO/ModelIO.h>
#import <NaturalLanguage/NaturalLanguage.h>
#import <NetworkExtension/NetworkExtension.h>
#import <NotificationCenter/NotificationCenter.h>
#import <PDFKit/PDFKit.h>
#import <PHASE/PHASE.h>
#import <PassKit/PassKit.h>
#import <Photos/Photos.h>
#import <PhotosUI/PhotosUI.h>
#import <PushKit/PushKit.h>
#import <QuartzCore/QuartzCore.h>
#import <ReplayKit/ReplayKit.h>
#import <SafariServices/SafariServices.h>
#import <SceneKit/SceneKit.h>
#import <SensorKit/SensorKit.h>
#import <Speech/Speech.h>
#import <SpriteKit/SpriteKit.h>
#import <StoreKit/StoreKit.h>
#import <Symbols/Symbols.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <UserNotifications/UserNotifications.h>
#import <Vision/Vision.h>
#import <VisionKit/VisionKit.h>
#import <WebKit/WebKit.h>

#define FRAMEWORK_CLASSES(CHECK) \
    CHECK(ARKit, ARSession) \
    CHECK(AVFAudio, AVAudioEngine) \
    CHECK(AVFoundation, AVCapturePhotoOutput) \
    CHECK(AVKit, AVPlayerViewController) \
    CHECK(Accessibility, AXCustomContent) \
    CHECK(AdServices, AAAttribution) \
    CHECK(AppClip, APActivationPayload) \
    CHECK(AppTrackingTransparency, ATTrackingManager) \
    CHECK(AuthenticationServices, ASWebAuthenticationSession) \
    CHECK(BackgroundTasks, BGTaskScheduler) \
    CHECK(CallKit, CXProvider) \
    CHECK(CarPlay, CPListTemplate) \
    CHECK(CloudKit, CKRecord) \
    CHECK(Contacts, CNContact) \
    CHECK(CoreData, NSPersistentContainer) \
    CHECK(CoreHaptics, CHHapticEngine) \
    CHECK(CoreLocation, CLBeaconRegion) \
    CHECK(CoreML, MLModel) \
    CHECK(CoreMotion, CMPedometer) \
    CHECK(CoreNFC, NFCNDEFReaderSession) \
    CHECK(CoreSpotlight, CSSearchableItem) \
    CHECK(DeviceCheck, DCDevice) \
    CHECK(ExposureNotification, ENManager) \
    CHECK(FileProvider, NSFileProviderManager) \
    CHECK(GameController, GCController) \
    CHECK(GameplayKit, GKEntity) \
    CHECK(HealthKit, HKHealthStore) \
    CHECK(HomeKit, HMHomeManager) \
    CHECK(Intents, INInteraction) \
    CHECK(IntentsUI, INUIAddVoiceShortcutButton) \
    CHECK(JavaScriptCore, JSContext) \
    CHECK(LinkPresentation, LPLinkMetadata) \
    CHECK(LocalAuthentication, LAContext) \
    CHECK(MLCompute, MLCGraph) \
    CHECK(MapKit, MKLocalSearchCompleter) \
    CHECK(MediaPlayer, MPRemoteCommandCenter) \
    CHECK(Messages, MSMessage) \
    CHECK(Metal, MTLTextureDescriptor) \
    CHECK(MetalKit, MTKView) \
    CHECK(MetalPerformanceShaders, MPSKernel) \
    CHECK(MetalPerformanceShadersGraph, MPSGraph) \
    CHECK(MetricKit, MXMetricManager) \
    CHECK(ModelIO, MDLAsset) \
    CHECK(NaturalLanguage, NLTokenizer) \
    CHECK(NetworkExtension, NEHotspotConfigurationManager) \
    CHECK(NotificationCenter, NCWidgetController) \
    CHECK(PDFKit, PDFDocument) \
    CHECK(PHASE, PHASEEngine) \
    CHECK(PassKit, PKPaymentRequest) \
    CHECK(Photos, PHAsset) \
    CHECK(PhotosUI, PHPickerViewController) \
    CHECK(PushKit, PKPushRegistry) \
    CHECK(QuartzCore, CAMetalLayer) \
    CHECK(ReplayKit, RPScreenRecorder) \
    CHECK(SafariServices, SFSafariViewController) \
    CHECK(SceneKit, SCNScene) \
    CHECK(SensorKit, SRSensorReader) \
    CHECK(Speech, SFSpeechRecognizer) \
    CHECK(SpriteKit, SKScene) \
    CHECK(StoreKit, SKProductsRequest) \
    CHECK(Symbols, NSSymbolEffect) \
    CHECK(UniformTypeIdentifiers, UTType) \
    CHECK(UserNotifications, UNUserNotificationCenter) \
    CHECK(Vision, VNImageRequestHandler) \
    CHECK(VisionKit, VNDocumentCameraViewController) \
    CHECK(WebKit, WKWebView)
