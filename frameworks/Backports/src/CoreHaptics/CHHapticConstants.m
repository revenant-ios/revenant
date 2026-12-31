#import "RevenantCoreHaptics.h"

CHHapticEventType BACKPORT_IMPL(CHHapticEventTypeHapticTransient) = @"HapticTransient";
CHHapticEventType BACKPORT_IMPL(CHHapticEventTypeHapticContinuous) = @"HapticContinuous";
CHHapticEventParameterID BACKPORT_IMPL(CHHapticEventParameterIDHapticIntensity) = @"HapticIntensity";
CHHapticEventParameterID BACKPORT_IMPL(CHHapticEventParameterIDHapticSharpness) = @"HapticSharpness";
CHHapticDynamicParameterID BACKPORT_IMPL(CHHapticDynamicParameterIDHapticIntensityControl) = @"HapticIntensityControl";
CHHapticDynamicParameterID BACKPORT_IMPL(CHHapticDynamicParameterIDHapticSharpnessControl) = @"HapticSharpnessControl";
CHHapticPatternKey BACKPORT_IMPL(CHHapticPatternKeyVersion) = @"Version";
CHHapticPatternKey BACKPORT_IMPL(CHHapticPatternKeyPattern) = @"Pattern";
CHHapticPatternKey BACKPORT_IMPL(CHHapticPatternKeyEvent) = @"Event";
CHHapticPatternKey BACKPORT_IMPL(CHHapticPatternKeyEventType) = @"EventType";
CHHapticPatternKey BACKPORT_IMPL(CHHapticPatternKeyTime) = @"Time";
CHHapticPatternKey BACKPORT_IMPL(CHHapticPatternKeyEventDuration) = @"EventDuration";
CHHapticPatternKey BACKPORT_IMPL(CHHapticPatternKeyEventWaveformPath) = @"EventWaveformPath";
CHHapticPatternKey BACKPORT_IMPL(CHHapticPatternKeyEventParameters) = @"EventParameters";
CHHapticPatternKey BACKPORT_IMPL(CHHapticPatternKeyEventWaveformUseVolumeEnvelope) = @"EventWaveformUseVolumeEnvelope";
CHHapticPatternKey BACKPORT_IMPL(CHHapticPatternKeyEventWaveformLoopEnabled) = @"EventWaveformLoopEnabled";
CHHapticPatternKey BACKPORT_IMPL(CHHapticPatternKeyParameter) = @"Parameter";
CHHapticPatternKey BACKPORT_IMPL(CHHapticPatternKeyParameterID) = @"ParameterID";
CHHapticPatternKey BACKPORT_IMPL(CHHapticPatternKeyParameterValue) = @"ParameterValue";
CHHapticPatternKey BACKPORT_IMPL(CHHapticPatternKeyParameterCurve) = @"ParameterCurve";
CHHapticPatternKey BACKPORT_IMPL(CHHapticPatternKeyParameterCurveControlPoints) = @"ParameterCurveControlPoints";
CHHapticEventType BACKPORT_IMPL(CHHapticEventTypeAudioContinuous) = @"AudioContinuous";
CHHapticEventType BACKPORT_IMPL(CHHapticEventTypeAudioCustom) = @"AudioCustom";
CHHapticEventParameterID BACKPORT_IMPL(CHHapticEventParameterIDAttackTime) = @"AttackTime";
CHHapticEventParameterID BACKPORT_IMPL(CHHapticEventParameterIDDecayTime) = @"DecayTime";
CHHapticEventParameterID BACKPORT_IMPL(CHHapticEventParameterIDReleaseTime) = @"ReleaseTime";
CHHapticEventParameterID BACKPORT_IMPL(CHHapticEventParameterIDSustained) = @"Sustained";
CHHapticEventParameterID BACKPORT_IMPL(CHHapticEventParameterIDAudioVolume) = @"AudioVolume";
CHHapticEventParameterID BACKPORT_IMPL(CHHapticEventParameterIDAudioPitch) = @"AudioPitch";
CHHapticEventParameterID BACKPORT_IMPL(CHHapticEventParameterIDAudioPan) = @"AudioPan";
CHHapticEventParameterID BACKPORT_IMPL(CHHapticEventParameterIDAudioBrightness) = @"AudioBrightness";
CHHapticDynamicParameterID BACKPORT_IMPL(CHHapticDynamicParameterIDHapticAttackTimeControl) = @"HapticAttackTimeControl";
CHHapticDynamicParameterID BACKPORT_IMPL(CHHapticDynamicParameterIDHapticDecayTimeControl) = @"HapticDecayTimeControl";
CHHapticDynamicParameterID BACKPORT_IMPL(CHHapticDynamicParameterIDHapticReleaseTimeControl) = @"HapticReleaseTimeControl";
CHHapticDynamicParameterID BACKPORT_IMPL(CHHapticDynamicParameterIDAudioVolumeControl) = @"AudioVolumeControl";
CHHapticDynamicParameterID BACKPORT_IMPL(CHHapticDynamicParameterIDAudioPanControl) = @"AudioPanControl";
CHHapticDynamicParameterID BACKPORT_IMPL(CHHapticDynamicParameterIDAudioBrightnessControl) = @"AudioBrightnessControl";
CHHapticDynamicParameterID BACKPORT_IMPL(CHHapticDynamicParameterIDAudioPitchControl) = @"AudioPitchControl";
CHHapticDynamicParameterID BACKPORT_IMPL(CHHapticDynamicParameterIDAudioAttackTimeControl) = @"AudioAttackTimeControl";
CHHapticDynamicParameterID BACKPORT_IMPL(CHHapticDynamicParameterIDAudioDecayTimeControl) = @"AudioDecayTimeControl";
CHHapticDynamicParameterID BACKPORT_IMPL(CHHapticDynamicParameterIDAudioReleaseTimeControl) = @"AudioReleaseTimeControl";
CHHapticAudioResourceKey BACKPORT_IMPL(CHHapticAudioResourceKeyUseVolumeEnvelope) = @"UseVolumeEnvelope";
CHHapticAudioResourceKey BACKPORT_IMPL(CHHapticAudioResourceKeyLoopEnabled) = @"LoopEnabled";

NSError *revenant_corehaptics_error(CHHapticErrorCode code)
{
    return [NSError errorWithDomain:CoreHapticsErrorDomain code:code userInfo:nil];
}
