//
//  RuleIdentifier.swift
//  SwiftProjectLint
//
//  Created by joe cursio on 7/14/25.
//
import Foundation

/// Enum representing all available lint rules in the system.
/// This provides type-safe rule identification and eliminates string matching issues.
public enum RuleIdentifier: String, CaseIterable, Codable, Sendable {
    // State Management Rules
    case relatedDuplicateStateVariable = "Related Duplicate State Variable"
    case uninitializedStateVariable = "Uninitialized State Variable"
    case missingStateObject = "Missing StateObject"
    case unusedStateVariable = "Unused State Variable"
    case fatView = "Fat View"
    case tooManyEnvironmentObjects = "Too Many Environment Objects"
    case mutuallyExclusivePresentationState = "Mutually Exclusive Presentation State"
    case flagOptionalPairState = "Flag Optional Pair State"
    case redundantDerivedProperty = "Redundant Derived Property"

    // Performance Rules
    case anyViewUsage = "AnyView Usage"
    case expensiveOperationInViewBody = "Expensive Operation in View Body"
    case forEachWithoutID = "ForEach Without ID"
    case largeViewBody = "Large View Body"
    case largeViewHelper = "Large View Helper"
    case forEachSelfID = "ForEach Self ID"
    case volatileViewID = "Volatile View ID"
    case unnecessaryViewUpdate = "Unnecessary View Update"
    case viewBuilderComplexity = "ViewBuilder Complexity"
    case customModifierPerformance = "Custom Modifier Performance"
    case deprecatedAnimation = "Deprecated Animation"
    case animationInHighFrequencyUpdate = "Animation in High Frequency Update"
    case excessiveSpringAnimations = "Excessive Spring Animations"
    case longAnimationDuration = "Long Animation Duration"
    case withAnimationInOnAppear = "withAnimation in onAppear"
    case animationWithoutStateChange = "Animation Without State Change"
    case conflictingAnimations = "Conflicting Animations"
    case matchedGeometryEffectMisuse = "matchedGeometryEffect Misuse"
    case defaultAnimationCurve = "Default Animation Curve"
    case hardcodedAnimationValues = "Hardcoded Animation Values"

    // Architecture Rules
    case missingDependencyInjection = "Missing Dependency Injection"
    case fatViewDetection = "Fat View Detection"
    case directInstantiation = "Direct Instantiation"
    case concreteTypeUsage = "Concrete Type Usage"
    case accessingImplementationDetails = "Accessing Implementation Details"
    case singletonUsage = "Singleton Usage"
    case lawOfDemeter = "Law of Demeter"
    case wideReachThrough = "Wide Reach-Through"
    case fatProtocol = "Fat Protocol"
    case singleImplementationProtocol = "Single Implementation Protocol"
    case mirrorProtocol = "Mirror Protocol"
    case duplicateStructShape = "Duplicate Struct Shape"
    case sharedDomainEnumField = "Shared Domain-Enum Field"
    case primitiveBypassingItsDomainType = "Primitive Bypassing Its Domain Type"
    case primitiveNamedForItsDomainType = "Primitive Named For Its Domain Type"
    case scatteredEnumMapping = "Scattered Enum Mapping"
    case duplicateEnumMapping = "Duplicate Enum Mapping"
    case parallelEnumShape = "Parallel Enum Shape"
    case unusedProtocolAbstraction = "Unused Protocol Abstraction"
    case unusedProtocolRequirement = "Unused Protocol Requirement"
    case couldAdoptProtocol = "Could Adopt Protocol"
    case hoistableConformerMember = "Hoistable Conformer Member"
    case hoistableSequenceOperation = "Hoistable Sequence Operation"
    case subclassedForMocking = "Subclassed For Mocking"
    case unabstractedFileIO = "Unabstracted File IO"
    case computedPropertyView = "Computed Property View"
    case swiftDataUniqueAttributeCloudKit = "SwiftData Unique Attribute CloudKit"
    case godViewModel = "God View Model"
    case viewModelDirectDBAccess = "View Model Direct DB Access"
    case circularDependency = "Circular Dependency"
    case architecturalBoundary = "Architectural Boundary"
    case booleanControlCoupling = "Boolean Control Coupling"
    case manualRegistrationList = "Manual Registration List"
    case parallelListDrift = "Parallel List Drift"
    case undeclaredTargetDependency = "Undeclared Target Dependency"
    case unusedTargetDependency = "Unused Target Dependency"
    case layerDependency = "Layer Dependency"

    // Code Quality Rules
    case magicNumber = "Magic Number"
    case magicLayoutNumber = "Magic Layout Number"
    case hardcodedStrings = "Hardcoded Strings"
    case missingDocumentation = "Missing Documentation"
    case protocolNamingSuffix = "Protocol Naming Suffix"
    case actorNamingSuffix = "Actor Naming Suffix"
    case actorAgentName = "Actor Agent Name"
    case nonActorAgentSuffix = "Non-Actor Agent Suffix"
    case propertyWrapperNamingSuffix = "Property Wrapper Naming Suffix"
    case macroNegation = "Macro Negation"
    case testMissingRequire = "Test Missing Require"
    case testMissingAssertion = "Test Missing Assertion"
    case testMissingExpect = "Test Missing Expect"
    case lowercasedContains = "Lowercased Contains"
    case multipleTypesPerFile = "Multiple Types Per File"
    case actorReentrancy = "Actor Reentrancy"
    case forceTry = "Force Try"
    case forceUnwrap = "Force Unwrap"
    case forceCast = "Force Cast"
    case unconditionalTrap = "Unconditional Trap"
    case printStatement = "Print Statement"
    case catchWithoutHandling = "Catch Without Handling"
    case todoComment = "TODO Comment"
    case swiftlintSuppression = "SwiftLint Suppression"
    case swiftprojectlintSuppression = "SwiftProjectLint Suppression"
    case taskDetached = "Task Detached"
    case asyncLetUnused = "Async Let Unused"
    case buttonClosureWrapping = "Button Closure Wrapping"
    case nonisolatedUnsafe = "Nonisolated Unsafe"
    case taskYieldOffload = "Task Yield Offload"
    case swallowedTaskError = "Swallowed Task Error"
    case missingCancellationCheck = "Missing Cancellation Check"
    case fireAndForgetTask = "Fire And Forget Task"
    case discardedTryResult = "Discarded Try Result"
    case mapUsedForSideEffects = "Map Used For Side Effects"
    case couldBePrivate = "Could Be Private"
    case publicInAppTarget = "Public in App Target"
    case couldBePrivateMember = "Could Be Private Member"
    case protocolCouldBePrivate = "Protocol Could Be Private"
    case variableShadowing = "Variable Shadowing"
    case uncheckedSendable = "Unchecked Sendable"
    case disfavoredOverload = "Disfavored Overload"
    case retroactiveConformance = "Retroactive Conformance"
    case preconcurrencyConformance = "Preconcurrency Conformance"
    case preconcurrencyImport = "Preconcurrency Import"
    case swallowedInjectionDowncast = "Swallowed Injection Downcast"
    case discardableResultMisuse = "Discardable Result Misuse"
    case stringSwitchOverEnum = "String Switch Over Enum"
    case effectCycle = "Effect Cycle"
    case fontWeightBold = "Font Weight Bold"
    case globalActorMismatch = "Global Actor Mismatch"
    case nestedGenericComplexity = "Nested Generic Complexity"
    case magicBooleanParameter = "Magic Boolean Parameter"
    case implicitCodableRawValue = "Implicit Codable Raw Value"
    case formatterInViewBody = "Formatter In View Body"
    case geometryReaderOveruse = "GeometryReader Overuse"
    case unboundedTaskGroup = "Unbounded Task Group"
    case onReceiveWithoutDebounce = "onReceive Without Debounce"
    case blockingIOOnMainActor = "Blocking I/O On Main Actor"
    case mainActorMissingOnUICode = "Main Actor Missing On UI Code"
    case observableMainActorMissing = "Observable Main Actor Missing"

    // Modernization Rules
    case dateNow = "Date Now"
    case dispatchMainAsync = "Dispatch Main Async"
    case threadSleep = "Thread Sleep"
    case legacyRandom = "Legacy Random"
    case cfAbsoluteTime = "CF Absolute Time"
    case legacyNotificationObserver = "Legacy Notification Observer"
    case completionHandlerDataTask = "Completion Handler Data Task"
    case taskInOnAppear = "Task in onAppear"
    case dispatchSemaphoreInAsync = "Dispatch Semaphore in Async"
    case navigationViewDeprecated = "NavigationView Deprecated"
    case observedObjectInline = "ObservedObject Inline"
    case onChangeOldAPI = "onChange Old API"
    case legacyObservableObject = "Legacy ObservableObject"
    case taskSleepNanoseconds = "Task Sleep Nanoseconds"
    case foregroundColorDeprecated = "Foreground Color Deprecated"
    case cornerRadiusDeprecated = "Corner Radius Deprecated"
    case legacyStringFormat = "Legacy String Format"
    case scrollViewReaderDeprecated = "ScrollViewReader Deprecated"
    case legacyReplacingOccurrences = "Legacy Replacing Occurrences"
    case tabItemDeprecated = "tabItem Deprecated"
    case legacyFormatter = "Legacy Formatter"
    case legacyImageRenderer = "Legacy Image Renderer"
    case scrollViewShowsIndicators = "ScrollView showsIndicators"
    case legacyArrayInit = "Legacy Array Init"
    case legacyClosureSyntax = "Legacy Closure Syntax"
    case ios17ObservationMigration = "iOS 17 Observation Migration"
    case memberImportVisibilityNotEnabled = "Member Import Visibility Not Enabled"

    // Security Rules
    case hardcodedSecret = "Hardcoded Secret"
    case insecureTransport = "Insecure Transport"
    case unsafeURL = "Unsafe URL"
    case userDefaultsSensitiveData = "User Defaults Sensitive Data"
    case loggingSensitiveData = "Logging Sensitive Data"

    // Accessibility Rules
    case missingAccessibilityLabel = "Missing Accessibility Label"
    case missingAccessibilityHint = "Missing Accessibility Hint"
    case inaccessibleColorUsage = "Inaccessible Color Usage"
    case iconOnlyButtonMissingLabel = "Icon-Only Button Missing Label"
    case navigationButtonShouldBeLink = "Navigation Button Should Be Link"
    case longTextAccessibility = "Long Text Accessibility"
    case hardcodedFontSize = "Hardcoded Font Size"
    case onTapGestureInsteadOfButton = "onTapGesture Instead of Button"
    case onTapGestureMissingAccessibility = "onTapGesture Missing Accessibility"
    case tapTargetTooSmall = "Tap Target Too Small"
    case missingDynamicTypeSupport = "Missing Dynamic Type Support"
    case decorativeImageMissingTrait = "Decorative Image Missing Trait"
    case toggleButtonMissingSelectedTrait = "Toggle Button Missing Selected Trait"
    case buttonTogglingBool = "Button Toggling Bool"
    case stackMissingAccessibilityGrouping = "Stack Missing Accessibility Grouping"
    case accessibilityHiddenConflict = "Accessibility Hidden Conflict"
    case sortPriorityWithoutContainer = "Sort Priority Without Container"
    case controlMissingAccessibilityLabel = "Control Missing Accessibility Label"
    case isButtonTraitWithoutAction = "isButton Trait Without Action"
    case animationWithoutReduceMotion = "Animation Without Reduce Motion"
    case unlabeledControl = "Unlabeled Control"

    // Memory Management Rules
    case potentialRetainCycle = "Potential Retain Cycle"
    case largeObjectInState = "Large Object in State"
    case unsafeMemoryAPI = "Unsafe Memory API"

    // Networking Rules
    case missingErrorHandling = "Missing Error Handling"
    case synchronousNetworkCall = "Synchronous Network Call"
    case urlSessionUnhandledError = "URLSession Unhandled Error"

    // UI Pattern Rules
    case nestedNavigationView = "Nested Navigation View"
    case missingPreview = "Missing Preview"
    case forEachWithSelfID = "ForEach With Self ID"
    case inconsistentStyling = "Inconsistent Styling"
    case basicErrorHandling = "Basic Error Handling"
    case modifierOrderIssue = "Modifier Order Issue"
    case imageWithoutResizable = "Image Without Resizable"

    // Idempotency Rules
    case idempotencyViolation = "Idempotency Violation"
    case nonIdempotentInRetryContext = "Non-Idempotent In Retry Context"
    case missingIdempotencyKey = "Missing Idempotency Key"
    case onceContractViolation = "Once Contract Violation"
    case unannotatedInStrictReplayableContext = "Unannotated In Strict Replayable Context"
    case tupleEqualityWithUnstableComponents = "Tuple Equality With Unstable Components"
    case nonIdempotentActionName = "Non-Idempotent Action Name"

    // Testability / PBT-readiness Rules
    case globalMutableState = "Global Mutable State"
    case nonInjectedNondeterminism = "Non-Injected Nondeterminism"
    case pureFunctionCandidate = "Pure Function Property-Test Candidate"
    case pureClosureCandidate = "Pure Closure Property-Test Candidate"

    /// A pure function that returns nothing and changes one value — an `inout` argument, or a
    /// `mutating` method's `self` — as a function of its inputs.
    case pureMutatorCandidate = "Pure Mutator Property-Test Candidate"
    case extractableTotalKernel = "Extractable Total Kernel"
    case missingEquatableOnStateType = "Missing Equatable on State Type"

    /// A pure function refused as a property-test candidate only because its result is not
    /// `Equatable` — and a bare conformance would be synthesized.
    case missingEquatableOnPureResult = "Missing Equatable on Pure Function Result"
    case impureCallInViewBody = "Impure Call in View Body"

    /// A ViewInspector test that hosts a view and only *then* inspects it. The
    /// inspection must be registered first; hosting drives it.
    case viewHostingBeforeInspection = "ViewHosting Before Inspection"

    /// A view reading `@Environment(SomeType.self)` with no inspection relay —
    /// so it cannot be inspected without trapping.
    case observableEnvViewMissingInspectionHook = "Observable Environment View Missing Inspection Hook"

    /// A ViewInspector test that reaches a view by walking the tree — an index, a second step
    /// down, a `parent()` — rather than searching for it, so the test is tied to the layout.
    case positionalViewLookup = "Positional View Lookup"

    /// A closure registered as a callback that writes to what it captured — the
    /// impure twin of `pureClosureCandidate`, which refutes exactly this shape.
    case unreachableEffectClosure = "Unreachable Effect Closure"

    /// The complement of `pureClosureCandidate` over the same call sites: the
    /// closures the purity oracle refuses, grouped by **why**.
    ///
    /// A census rather than a defect report, and deliberately **not** a seed —
    /// nothing downstream should point analysis at it. The census counts what is
    /// already testable; this counts what is standing in the way, which is the
    /// half a reader adopting property-based testing acts on. SwiftProjectLint#186.
    case impureClosureInventory = "Impure Closure Inventory"

    /// A function claiming `@ClockDeterministic` whose own body reaches for a
    /// clock nobody passed in. The only rule in the family that reports a
    /// *contradiction* rather than a smell: the author stated the property, so
    /// this is not advice about style.
    case contradictedClockDeterminism = "Contradicted Clock Determinism"

    /// A value rebuilt field-by-field from one you already have, where the initialiser has
    /// defaulted parameters — so a forgotten field takes its default SILENTLY.
    case lossyStructRebuild = "Lossy Struct Rebuild"

    /// A type that takes a value apart into storage and rebuilds it, hard-coding an empty value for
    /// a field on the way back — so that field never survives the round trip.
    case lossyRoundTrip = "Lossy Round Trip"

    /// An operand of an `||` or `&&` chain that can never change its result, because another
    /// operand implies it or is implied by it — `x.contains("a") || x.contains("ab")`.
    case subsumedCondition = "Subsumed Condition"

    /// A bitwise operator mixed with another operator, without parentheses, where Swift and C group
    /// differently — `1 << width - 1` is `(1 << width) - 1` in Swift and `1 << (width - 1)` in C.
    case unparenthesizedBitwiseOperator = "Unparenthesized Bitwise Operator"

    // Other/System Rules
    case fileParsingError = "File Parsing Error"
    case unknown = "Unknown"

    /// The cases that are actually rules — every case except the two sentinels.
    ///
    /// `unknown` and `fileParsingError` are `RuleIdentifier`s for plumbing reasons (a finding needs
    /// *some* identifier before its rule is resolved, and a file that fails to parse has to be
    /// reported as something), but a user cannot enable, disable, or select either one. They are
    /// the whole difference between `allCases.count` and the number of rules this tool has.
    ///
    /// Exists because that distinction was previously re-derived by an inline `subtracting` call at
    /// each site that needed it, which meant the definition of "a rule" was duplicated and the
    /// count in the README could disagree with the code without anything noticing — it did, by
    /// roughly a quarter.
    public static let selectableRules: Set<RuleIdentifier> =
        Set(allCases).subtracting(sentinels)

    /// Identifiers that exist to carry a state, not to name a rule. See `selectableRules`.
    public static let sentinels: Set<RuleIdentifier> = [.unknown, .fileParsingError]

    /// Returns the kebab-case key used in inline suppression comments.
    ///
    /// Example: `.forceTry` → `"force-try"` → `// swiftprojectlint:disable force-try`
    public var suppressionKey: String {
        rawValue
            .components(separatedBy: .whitespaces)
            .map { $0.lowercased() }
            .joined(separator: "-")
    }
}
