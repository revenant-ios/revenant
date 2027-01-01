# AuthenticationServices on iOS 6: the answers

The Swift interface of iOS 26.2 AuthenticationServices for `armv7-apple-ios6.0`. The module is built from
`frameworks/Backports/src/AuthenticationServices/Updater` with `-import-underlying-module`, as the build does. The digester check
(`tests/toolchain/authenticationservices_test.lua`) finds one difference, listed in
`frameworks/Backports/tests/AuthenticationServices/api-gaps.txt` with its reason.

iOS 6 has no passkeys, no Apple ID sign-in service and no credential provider extensions. Each API that needs one of them is
declared as Apple declares it, and each answers the way Apple's framework answers on a device without the feature. The answers
are the component's existing measured ones where the component has them.

## Performing a request

| Request | Creating it | Performing it | Reason |
| --- | --- | --- | --- |
| `ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest` and `...AssertionRequest` | works: an Objective-C request object | `ASAuthorizationErrorFailed` | iOS 6 has no platform authenticator. The controller's measured answer for passkey requests. |
| `ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest` and `...AssertionRequest` | works | `ASAuthorizationErrorFailed` | iOS 6 has no security key support. Same answer as passkeys. |
| `ASAuthorizationAccountCreationPlatformPublicKeyCredentialRequest` | works: a Swift request that encodes and decodes its fields | `ASAuthorizationErrorFailed` | Account creation uses the passkey path. The request marks itself with `revenant_markRequiresPasskeys`, and the controller reads the mark. |
| Apple ID requests | unchanged | `ASAuthorizationErrorUnknown` | The component's measured answer. |

The controller answers `Failed` for every request that carries the passkey mark, and for the passkey classes it already knew. It
does not answer silently: the error is always returned to the delegate.

## Methods that return values without a request

| API | Answer | Reason |
| --- | --- | --- |
| `ASAuthorizationWebBrowserPublicKeyCredentialManager.isDeviceConfiguredForPasskeys` | `false` | No passkeys on this device. |
| `requestAuthorizationForPublicKeyCredentials` | `.denied` | Authorization cannot be granted for a feature the device does not have. |
| `authorizationStateForPlatformCredentials` | `.denied` | Same reason. |
| `platformCredentials(forRelyingParty:)` | `[]` | A device without passkeys holds no platform credentials for any relying party. |
| `ASCredentialIdentityStore.credentialIdentities(forService:credentialIdentityTypes:)` | the password identities stored for the service, filtered by service and type | The store is real. It keeps password identities only, so a passkey type returns none. |

## Data that is implemented for real

Every value type encodes and decodes with the keys and encodings Apple's framework uses, and the Mac comparison in
`frameworks/Backports/tests/AuthenticationServices/Client/main.swift` prints the same 273 lines with this module and with Apple's:

- `ASAutoFillURLScope`, `ASContactIdentifierRequest`, `ASExportedCredentialData`, accounts, collections, items, credential scopes and
  fields, and the sixteen credential types.
- Data is unpadded base64url. The ssh private key is padded base64url. The TOTP secret is padded base32. Dates are the reference
  date's seconds. Items write nil `creationAt` and `modifiedAt` as `null`; collections omit them.
- Decoding refuses an unknown credential type, an unknown field type, a missing required key and an unknown format version.

The passkey data classes (`ASPasskeyCredentialIdentity`, `ASPasskeyCredentialRequest`, `ASPasskeyAssertionCredential`,
`ASPasskeyRegistrationCredential`) keep their values. Their extension inputs and outputs (PRF, large blob) are stored with the object
and read back; a client that builds a request sees the values it gave.

## Declared only

- `ASCredentialDataManager`, `ASCredentialExportManager` and `ASCredentialImportManager` throw `ASAuthorizationError.failed`: they
  need a credential provider extension, which iOS 6 does not have. The export options decode as Apple's do.
- `__ASAuthorizationPublicKeyCredentialPRFRegistrationInput.checkForSupport` is not declared. It is Apple's swift_private name for an
  Objective-C class, a compiler-internal name that no client refers to; the Swift-visible member
  `ASAuthorizationPublicKeyCredentialPRFRegistrationInput.checkForSupport` is declared.

## Not verified on a device

The performing answers above are the measured answers of the component and Apple's stated errors. They have not been run on an iOS 6
device or the emulator in this change.
