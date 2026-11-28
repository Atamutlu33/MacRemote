"""Generates MacRemote.xcodeproj (Xcode 16+ format with synchronized folders)."""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEAM = sys.argv[1] if len(sys.argv) > 1 else "RHR72XAAVL"

def oid(n):
    return f"AB{n:022X}"

PROJECT = oid(1)
MAIN_GROUP, PRODUCTS_GROUP = oid(2), oid(3)
G_SHARED, G_IOS, G_MAC = oid(10), oid(11), oid(12)
G_LIVE, G_WID = oid(13), oid(14)
P_IOS, P_MAC, P_WID = oid(20), oid(21), oid(22)
T_IOS, T_MAC, T_WID = oid(30), oid(31), oid(32)
SRC_WID, FW_WID, RES_WID, EMBED_IOS = oid(46), oid(47), oid(48), oid(49)
CL_WID, C_WID_D, C_WID_R = oid(53), oid(66), oid(67)
BF_EMBED, PROXY_WID, DEP_WID = oid(70), oid(71), oid(72)
SRC_IOS, FW_IOS, RES_IOS = oid(40), oid(41), oid(42)
SRC_MAC, FW_MAC, RES_MAC = oid(43), oid(44), oid(45)
CL_PROJ, CL_IOS, CL_MAC = oid(50), oid(51), oid(52)
C_PROJ_D, C_PROJ_R = oid(60), oid(61)
C_IOS_D, C_IOS_R = oid(62), oid(63)
C_MAC_D, C_MAC_R = oid(64), oid(65)

def settings(d, indent=4):
    pad = "\t" * indent
    out = []
    for k in sorted(d):
        v = d[k]
        if isinstance(v, list):
            items = "".join(f"{pad}\t{quote(x)},\n" for x in v)
            out.append(f"{pad}{quote(k)} = (\n{items}{pad});")
        else:
            out.append(f"{pad}{quote(k)} = {quote(v)};")
    return "\n".join(out)

def quote(s):
    s = str(s)
    safe = all(c.isalnum() or c in "._/" for c in s) and s != ""
    return s if safe else '"' + s.replace('\\', '\\\\').replace('"', '\\"') + '"'

COMMON = {
    "ALWAYS_SEARCH_USER_PATHS": "NO",
    "ASSETCATALOG_COMPILER_GENERATE_SWIFT_ASSET_SYMBOL_EXTENSIONS": "YES",
    "CLANG_ANALYZER_NONNULL": "YES",
    "CLANG_CXX_LANGUAGE_STANDARD": "gnu++20",
    "CLANG_ENABLE_MODULES": "YES",
    "CLANG_ENABLE_OBJC_ARC": "YES",
    "COPY_PHASE_STRIP": "NO",
    "ENABLE_STRICT_OBJC_MSGSEND": "YES",
    "ENABLE_USER_SCRIPT_SANDBOXING": "YES",
    "GCC_C_LANGUAGE_STANDARD": "gnu17",
    "GCC_NO_COMMON_BLOCKS": "YES",
    "LOCALIZATION_PREFERS_STRING_CATALOGS": "YES",
    "SWIFT_VERSION": "5.0",
}
PROJ_DEBUG = dict(COMMON, **{
    "DEBUG_INFORMATION_FORMAT": "dwarf",
    "ENABLE_TESTABILITY": "YES",
    "GCC_DYNAMIC_NO_PIC": "NO",
    "GCC_OPTIMIZATION_LEVEL": "0",
    "GCC_PREPROCESSOR_DEFINITIONS": ["DEBUG=1", "$(inherited)"],
    "ONLY_ACTIVE_ARCH": "YES",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "DEBUG $(inherited)",
    "SWIFT_OPTIMIZATION_LEVEL": "-Onone",
})
PROJ_RELEASE = dict(COMMON, **{
    "DEBUG_INFORMATION_FORMAT": "dwarf-with-dsym",
    "ENABLE_NS_ASSERTIONS": "NO",
    "SWIFT_COMPILATION_MODE": "wholemodule",
})

IOS = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": "1",
    "DEVELOPMENT_TEAM": TEAM,
    "ENABLE_PREVIEWS": "YES",
    "GENERATE_INFOPLIST_FILE": "YES",
    "INFOPLIST_FILE": "Config/iOS-Info.plist",
    "INFOPLIST_KEY_CFBundleDisplayName": "MacRemote",
    "INFOPLIST_KEY_LSApplicationCategoryType": "public.app-category.utilities",
    "INFOPLIST_KEY_NSFaceIDUsageDescription": "MacRemote uses Face ID to confirm it's you before unlocking your Mac.",
    "INFOPLIST_KEY_UIApplicationSceneManifest_Generation": "YES",
    "INFOPLIST_KEY_UIApplicationSupportsIndirectInputEvents": "YES",
    "INFOPLIST_KEY_UILaunchScreen_Generation": "YES",
    "INFOPLIST_KEY_NSSupportsLiveActivities": "YES",
    "INFOPLIST_KEY_UISupportedInterfaceOrientations_iPhone": "UIInterfaceOrientationPortrait UIInterfaceOrientationLandscapeLeft UIInterfaceOrientationLandscapeRight",
    "IPHONEOS_DEPLOYMENT_TARGET": "26.0",
    "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks"],
    "MARKETING_VERSION": "1.0",
    "PRODUCT_BUNDLE_IDENTIFIER": "com.atamutlu.MacRemote",
    "PRODUCT_NAME": "$(TARGET_NAME)",
    "SDKROOT": "iphoneos",
    "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator",
    "SUPPORTS_MACCATALYST": "NO",
    "SUPPORTS_MAC_DESIGNED_FOR_IPHONE_IPAD": "NO",
    "SWIFT_EMIT_LOC_STRINGS": "YES",
    "TARGETED_DEVICE_FAMILY": "1",
}
WID = {
    "CODE_SIGN_STYLE": "Automatic",
    "CURRENT_PROJECT_VERSION": "1",
    "DEVELOPMENT_TEAM": TEAM,
    "GENERATE_INFOPLIST_FILE": "YES",
    "INFOPLIST_FILE": "Config/Widgets-Info.plist",
    "INFOPLIST_KEY_CFBundleDisplayName": "MacRemote",
    "INFOPLIST_KEY_NSHumanReadableCopyright": "© 2026 Ata Mutlu",
    "IPHONEOS_DEPLOYMENT_TARGET": "26.0",
    "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/Frameworks", "@executable_path/../../Frameworks"],
    "MARKETING_VERSION": "1.0",
    "PRODUCT_BUNDLE_IDENTIFIER": "com.atamutlu.MacRemote.Widgets",
    "PRODUCT_NAME": "$(TARGET_NAME)",
    "SDKROOT": "iphoneos",
    "SKIP_INSTALL": "YES",
    "SUPPORTED_PLATFORMS": "iphoneos iphonesimulator",
    "SUPPORTS_MACCATALYST": "NO",
    "SWIFT_ACTIVE_COMPILATION_CONDITIONS": "WIDGET_EXTENSION $(inherited)",
    "SWIFT_EMIT_LOC_STRINGS": "YES",
    "TARGETED_DEVICE_FAMILY": "1",
}
MAC = {
    "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
    "ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "AccentColor",
    "CODE_SIGN_IDENTITY": "-",
    "CODE_SIGN_STYLE": "Manual",
    "COMBINE_HIDPI_IMAGES": "YES",
    "CURRENT_PROJECT_VERSION": "1",
    "DEVELOPMENT_TEAM": "",
    "ENABLE_APP_SANDBOX": "NO",
    "ENABLE_HARDENED_RUNTIME": "NO",
    "ENABLE_PREVIEWS": "YES",
    "GENERATE_INFOPLIST_FILE": "YES",
    "INFOPLIST_FILE": "Config/Mac-Info.plist",
    "INFOPLIST_KEY_CFBundleDisplayName": "MacRemote",
    "INFOPLIST_KEY_LSApplicationCategoryType": "public.app-category.utilities",
    "INFOPLIST_KEY_LSUIElement": "YES",
    "INFOPLIST_KEY_NSHumanReadableCopyright": "© 2026 Ata Mutlu",
    "LD_RUNPATH_SEARCH_PATHS": ["$(inherited)", "@executable_path/../Frameworks"],
    "MACOSX_DEPLOYMENT_TARGET": "14.0",
    "MARKETING_VERSION": "1.0",
    "PRODUCT_BUNDLE_IDENTIFIER": "com.atamutlu.MacRemoteHelper",
    "PRODUCT_NAME": "$(TARGET_NAME)",
    "SDKROOT": "macosx",
    "SWIFT_EMIT_LOC_STRINGS": "YES",
}

def conf(cid, name, d):
    return f"""\t\t{cid} /* {name} */ = {{
\t\t\tisa = XCBuildConfiguration;
\t\t\tbuildSettings = {{
{settings(d)}
\t\t\t}};
\t\t\tname = {name};
\t\t}};"""

def target(tid, name, product, product_name, phases, groups, conflist, ptype="com.apple.product-type.application", deps=()):
    return f"""\t\t{tid} /* {name} */ = {{
\t\t\tisa = PBXNativeTarget;
\t\t\tbuildConfigurationList = {conflist};
\t\t\tbuildPhases = (
{''.join(f'				{p},\n' for p in phases)}\t\t\t);
\t\t\tbuildRules = (
\t\t\t);
\t\t\tdependencies = (
{''.join(f'				{d},\n' for d in deps)}\t\t\t);
\t\t\tfileSystemSynchronizedGroups = (
{''.join(f'				{g},\n' for g in groups)}\t\t\t);
\t\t\tname = {name};
\t\t\tpackageProductDependencies = (
\t\t\t);
\t\t\tproductName = {name};
\t\t\tproductReference = {product};
\t\t\tproductType = "{ptype}";
\t\t}};"""

def phase(pid, isa):
    return f"""\t\t{pid} = {{
\t\t\tisa = {isa};
\t\t\tbuildActionMask = 2147483647;
\t\t\tfiles = (
\t\t\t);
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};"""

pbx = f"""// !$*UTF8*$!
{{
\tarchiveVersion = 1;
\tclasses = {{
\t}};
\tobjectVersion = 77;
\tobjects = {{

/* Begin PBXFileReference section */
\t\t{P_IOS} /* MacRemote.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = MacRemote.app; sourceTree = BUILT_PRODUCTS_DIR; }};
\t\t{P_MAC} /* MacRemoteHelper.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = MacRemoteHelper.app; sourceTree = BUILT_PRODUCTS_DIR; }};
\t\t{P_WID} /* MacRemoteWidgets.appex */ = {{isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; includeInIndex = 0; path = MacRemoteWidgets.appex; sourceTree = BUILT_PRODUCTS_DIR; }};
/* End PBXFileReference section */

/* Begin PBXBuildFile section */
\t\t{BF_EMBED} /* MacRemoteWidgets.appex in Embed Foundation Extensions */ = {{isa = PBXBuildFile; fileRef = {P_WID} /* MacRemoteWidgets.appex */; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};
/* End PBXBuildFile section */

/* Begin PBXContainerItemProxy section */
\t\t{PROXY_WID} /* PBXContainerItemProxy */ = {{
\t\t\tisa = PBXContainerItemProxy;
\t\t\tcontainerPortal = {PROJECT} /* Project object */;
\t\t\tproxyType = 1;
\t\t\tremoteGlobalIDString = {T_WID};
\t\t\tremoteInfo = MacRemoteWidgets;
\t\t}};
/* End PBXContainerItemProxy section */

/* Begin PBXCopyFilesBuildPhase section */
\t\t{EMBED_IOS} /* Embed Foundation Extensions */ = {{
\t\t\tisa = PBXCopyFilesBuildPhase;
\t\t\tbuildActionMask = 2147483647;
\t\t\tdstPath = "";
\t\t\tdstSubfolderSpec = 13;
\t\t\tfiles = (
\t\t\t\t{BF_EMBED} /* MacRemoteWidgets.appex in Embed Foundation Extensions */,
\t\t\t);
\t\t\tname = "Embed Foundation Extensions";
\t\t\trunOnlyForDeploymentPostprocessing = 0;
\t\t}};
/* End PBXCopyFilesBuildPhase section */

/* Begin PBXTargetDependency section */
\t\t{DEP_WID} /* PBXTargetDependency */ = {{
\t\t\tisa = PBXTargetDependency;
\t\t\ttarget = {T_WID} /* MacRemoteWidgets */;
\t\t\ttargetProxy = {PROXY_WID} /* PBXContainerItemProxy */;
\t\t}};
/* End PBXTargetDependency section */

/* Begin PBXFileSystemSynchronizedRootGroup section */
\t\t{G_SHARED} /* Shared */ = {{isa = PBXFileSystemSynchronizedRootGroup; path = Shared; sourceTree = "<group>"; }};
\t\t{G_IOS} /* iOS */ = {{isa = PBXFileSystemSynchronizedRootGroup; path = iOS; sourceTree = "<group>"; }};
\t\t{G_MAC} /* Mac */ = {{isa = PBXFileSystemSynchronizedRootGroup; path = Mac; sourceTree = "<group>"; }};
\t\t{G_LIVE} /* LiveShared */ = {{isa = PBXFileSystemSynchronizedRootGroup; path = LiveShared; sourceTree = "<group>"; }};
\t\t{G_WID} /* Widgets */ = {{isa = PBXFileSystemSynchronizedRootGroup; path = Widgets; sourceTree = "<group>"; }};
/* End PBXFileSystemSynchronizedRootGroup section */

/* Begin PBXFrameworksBuildPhase section */
{phase(FW_IOS, 'PBXFrameworksBuildPhase')}
{phase(FW_MAC, 'PBXFrameworksBuildPhase')}
{phase(FW_WID, 'PBXFrameworksBuildPhase')}
/* End PBXFrameworksBuildPhase section */

/* Begin PBXGroup section */
\t\t{MAIN_GROUP} = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{G_SHARED} /* Shared */,
\t\t\t\t{G_IOS} /* iOS */,
\t\t\t\t{G_MAC} /* Mac */,
\t\t\t\t{G_LIVE} /* LiveShared */,
\t\t\t\t{G_WID} /* Widgets */,
\t\t\t\t{PRODUCTS_GROUP} /* Products */,
\t\t\t);
\t\t\tsourceTree = "<group>";
\t\t}};
\t\t{PRODUCTS_GROUP} /* Products */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
\t\t\t\t{P_IOS} /* MacRemote.app */,
\t\t\t\t{P_MAC} /* MacRemoteHelper.app */,
\t\t\t\t{P_WID} /* MacRemoteWidgets.appex */,
\t\t\t);
\t\t\tname = Products;
\t\t\tsourceTree = "<group>";
\t\t}};
/* End PBXGroup section */

/* Begin PBXNativeTarget section */
{target(T_IOS, 'MacRemote', P_IOS, 'MacRemote.app', [SRC_IOS, FW_IOS, RES_IOS, EMBED_IOS], [G_SHARED, G_IOS, G_LIVE], CL_IOS, deps=[DEP_WID])}
{target(T_WID, 'MacRemoteWidgets', P_WID, 'MacRemoteWidgets.appex', [SRC_WID, FW_WID, RES_WID], [G_LIVE, G_WID], CL_WID, ptype="com.apple.product-type.app-extension")}
{target(T_MAC, 'MacRemoteHelper', P_MAC, 'MacRemoteHelper.app', [SRC_MAC, FW_MAC, RES_MAC], [G_SHARED, G_MAC], CL_MAC)}
/* End PBXNativeTarget section */

/* Begin PBXProject section */
\t\t{PROJECT} /* Project object */ = {{
\t\t\tisa = PBXProject;
\t\t\tattributes = {{
\t\t\t\tBuildIndependentTargetsInParallel = 1;
\t\t\t\tLastSwiftUpdateCheck = 1600;
\t\t\t\tLastUpgradeCheck = 1600;
\t\t\t\tTargetAttributes = {{
\t\t\t\t\t{T_IOS} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;
\t\t\t\t\t}};
\t\t\t\t\t{T_MAC} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;
\t\t\t\t\t}};
\t\t\t\t\t{T_WID} = {{
\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;
\t\t\t\t\t}};
\t\t\t\t}};
\t\t\t}};
\t\t\tbuildConfigurationList = {CL_PROJ};
\t\t\tdevelopmentRegion = en;
\t\t\thasScannedForEncodings = 0;
\t\t\tknownRegions = (
\t\t\t\ten,
\t\t\t\ttr,
\t\t\t\tBase,
\t\t\t);
\t\t\tmainGroup = {MAIN_GROUP};
\t\t\tminimizedProjectReferenceProxies = 1;
\t\t\tpreferredProjectObjectVersion = 77;
\t\t\tproductRefGroup = {PRODUCTS_GROUP} /* Products */;
\t\t\tprojectDirPath = "";
\t\t\tprojectRoot = "";
\t\t\ttargets = (
\t\t\t\t{T_IOS} /* MacRemote */,
\t\t\t\t{T_MAC} /* MacRemoteHelper */,
\t\t\t\t{T_WID} /* MacRemoteWidgets */,
\t\t\t);
\t\t}};
/* End PBXProject section */

/* Begin PBXResourcesBuildPhase section */
{phase(RES_IOS, 'PBXResourcesBuildPhase')}
{phase(RES_MAC, 'PBXResourcesBuildPhase')}
{phase(RES_WID, 'PBXResourcesBuildPhase')}
/* End PBXResourcesBuildPhase section */

/* Begin PBXSourcesBuildPhase section */
{phase(SRC_IOS, 'PBXSourcesBuildPhase')}
{phase(SRC_MAC, 'PBXSourcesBuildPhase')}
{phase(SRC_WID, 'PBXSourcesBuildPhase')}
/* End PBXSourcesBuildPhase section */

/* Begin XCBuildConfiguration section */
{conf(C_PROJ_D, 'Debug', PROJ_DEBUG)}
{conf(C_PROJ_R, 'Release', PROJ_RELEASE)}
{conf(C_IOS_D, 'Debug', IOS)}
{conf(C_IOS_R, 'Release', IOS)}
{conf(C_MAC_D, 'Debug', MAC)}
{conf(C_MAC_R, 'Release', MAC)}
{conf(C_WID_D, 'Debug', WID)}
{conf(C_WID_R, 'Release', WID)}
/* End XCBuildConfiguration section */

/* Begin XCConfigurationList section */
\t\t{CL_PROJ} = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{C_PROJ_D} /* Debug */,
\t\t\t\t{C_PROJ_R} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{CL_IOS} = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{C_IOS_D} /* Debug */,
\t\t\t\t{C_IOS_R} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{CL_WID} = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{C_WID_D} /* Debug */,
\t\t\t\t{C_WID_R} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
\t\t{CL_MAC} = {{
\t\t\tisa = XCConfigurationList;
\t\t\tbuildConfigurations = (
\t\t\t\t{C_MAC_D} /* Debug */,
\t\t\t\t{C_MAC_R} /* Release */,
\t\t\t);
\t\t\tdefaultConfigurationIsVisible = 0;
\t\t\tdefaultConfigurationName = Release;
\t\t}};
/* End XCConfigurationList section */
\t}};
\trootObject = {PROJECT} /* Project object */;
}}
"""

proj_dir = os.path.join(ROOT, "MacRemote.xcodeproj")
os.makedirs(os.path.join(proj_dir, "xcshareddata/xcschemes"), exist_ok=True)
with open(os.path.join(proj_dir, "project.pbxproj"), "w", encoding="utf-8") as f:
    f.write(pbx)

def scheme(tid, name, product):
    ref = f"""<BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{tid}"
               BuildableName = "{product}"
               BlueprintName = "{name}"
               ReferencedContainer = "container:MacRemote.xcodeproj">
            </BuildableReference>"""
    return f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            {ref}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         {ref}
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
         {ref}
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""

for tid, name, product in ((T_IOS, "MacRemote", "MacRemote.app"), (T_MAC, "MacRemoteHelper", "MacRemoteHelper.app")):
    with open(os.path.join(proj_dir, f"xcshareddata/xcschemes/{name}.xcscheme"), "w") as f:
        f.write(scheme(tid, name, product))
print("project written, team =", repr(TEAM))
