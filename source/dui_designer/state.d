/// Top-level application state, demo version selection, and persistent settings for DUI Designer.
module dui_designer.state;

import dui;
import dui.settings_shell : SettingsShellState;
import dui.updates_diagnostics : UpdatesDiagnosticsModel;
import dui_designer.builder_model : BuilderState;
import dui_designer.changelog_data : activeChangelogVersion;
import dui_designer.designer_splash : designerVersion;
import dui_designer.load_perf_panel : loadStudioLoadMetricsReport, StudioLoadMetricsReport;
import std.file : exists, mkdirRecurse, readText, write;
import std.json : JSONType, JSONValue, parseJSON;
import std.path : buildPath, dirName;
import std.process : environment;

/// Active top-level workspace view inside DUI Designer.
enum DesignerView : ubyte
{
    builder,
    loadPerf,
    settings,
}

/// Map any Builder palette component type to its showcase section ID in `dui-demo`.
string demoSectionForComponent(string type) @safe pure nothrow
{
    switch (type)
    {
    case "StyledButton":
        return "buttons";
    case "TextField":
    case "SearchField":
    case "Switch":
    case "CheckBox":
    case "Slider":
        return "inputs";
    case "SegmentedControl":
    case "RadioGroup":
        return "selects";
    case "Label":
    case "CardHeader":
    case "SectionHeader":
    case "Badge":
    case "StatusTag":
    case "Alert":
    case "ProgressBar":
    case "MeterBar":
    case "MetricStatCard":
        return "display";
    case "Sparkline":
        return "collections-charts";
    case "VStack":
    case "HStack":
    case "Card":
    case "GroupBox":
    case "Expander":
    case "Separator":
    case "Spacer":
        return "layout";
    case "TabBar":
    case "Breadcrumb":
    case "LaunchSplash":
        return "nav-overlays";
    default:
        return "overview";
    }
}

/// Persisted user preferences (`%LOCALAPPDATA%\dlang-supplemental\dui-designer\config.json`).
struct DesignerConfig
{
    string lastSeenChangelogVersion;
    bool showWhatsNewAfterUpdate = true;
    bool autoCheckUpdates = true;
    bool verboseLogging = false;
    string lastThemeMode = "";
    string backdropMaterial = "solid";
    bool inAppGlass = true;
    string colorManagementMode = "auto";
    string appColorSpace = "srgb";
    string targetSpaceOverride = "srgb";
    string gamutMapping = "oklch-css4";
    bool softProofOutOfGamut = false;
}

string designerConfigDir() @safe
{
    version (Windows)
    {
        auto base = environment.get("LOCALAPPDATA", "");
        if (!base.length)
            base = environment.get("USERPROFILE", ".");
        return buildPath(base, "dlang-supplemental", "dui-designer");
    }
    else
    {
        auto xdg = environment.get("XDG_CONFIG_HOME", "");
        if (xdg.length)
            return buildPath(xdg, "dlang-supplemental", "dui-designer");
        auto home = environment.get("HOME", ".");
        return buildPath(home, ".config", "dlang-supplemental", "dui-designer");
    }
}

string designerConfigPath() @safe
{
    return buildPath(designerConfigDir(), "config.json");
}

DesignerConfig loadDesignerConfig() @trusted
{
    DesignerConfig cfg;
    const p = designerConfigPath();
    if (!exists(p))
    {
        cfg.lastSeenChangelogVersion = activeChangelogVersion();
        saveDesignerConfig(cfg);
        return cfg;
    }
    try
    {
        auto j = parseJSON(readText(p));
        if (j.type == JSONType.object)
        {
            if (auto v = "lastSeenChangelogVersion" in j.object)
                if (v.type == JSONType.string)
                    cfg.lastSeenChangelogVersion = v.str;
            if (auto v = "showWhatsNewAfterUpdate" in j.object)
                if (v.type == JSONType.true_ || v.type == JSONType.false_)
                    cfg.showWhatsNewAfterUpdate = v.boolean;
            if (auto v = "autoCheckUpdates" in j.object)
                if (v.type == JSONType.true_ || v.type == JSONType.false_)
                    cfg.autoCheckUpdates = v.boolean;
            if (auto v = "verboseLogging" in j.object)
                if (v.type == JSONType.true_ || v.type == JSONType.false_)
                    cfg.verboseLogging = v.boolean;
            if (auto v = "lastThemeMode" in j.object)
                if (v.type == JSONType.string)
                    cfg.lastThemeMode = v.str;
            if (auto v = "backdropMaterial" in j.object)
                if (v.type == JSONType.string)
                    cfg.backdropMaterial = v.str;
            if (auto v = "inAppGlass" in j.object)
                if (v.type == JSONType.true_ || v.type == JSONType.false_)
                    cfg.inAppGlass = v.boolean;
            if (auto v = "colorManagementMode" in j.object)
                if (v.type == JSONType.string)
                    cfg.colorManagementMode = v.str;
            if (auto v = "appColorSpace" in j.object)
                if (v.type == JSONType.string)
                    cfg.appColorSpace = v.str;
            if (auto v = "targetSpaceOverride" in j.object)
                if (v.type == JSONType.string)
                    cfg.targetSpaceOverride = v.str;
            if (auto v = "gamutMapping" in j.object)
                if (v.type == JSONType.string)
                    cfg.gamutMapping = v.str;
            if (auto v = "softProofOutOfGamut" in j.object)
                if (v.type == JSONType.true_ || v.type == JSONType.false_)
                    cfg.softProofOutOfGamut = v.boolean;
        }
    }
    catch (Exception)
    {
    }
    return cfg;
}

void saveDesignerConfig(const ref DesignerConfig cfg) @trusted
{
    try
    {
        const p = designerConfigPath();
        const dir = dirName(p);
        if (!exists(dir))
            mkdirRecurse(dir);
        JSONValue[string] jm;
        jm["lastSeenChangelogVersion"] = JSONValue(cfg.lastSeenChangelogVersion);
        jm["showWhatsNewAfterUpdate"] = JSONValue(cfg.showWhatsNewAfterUpdate);
        jm["autoCheckUpdates"] = JSONValue(cfg.autoCheckUpdates);
        jm["verboseLogging"] = JSONValue(cfg.verboseLogging);
        jm["lastThemeMode"] = JSONValue(cfg.lastThemeMode);
        jm["backdropMaterial"] = JSONValue(cfg.backdropMaterial);
        jm["inAppGlass"] = JSONValue(cfg.inAppGlass);
        jm["colorManagementMode"] = JSONValue(cfg.colorManagementMode);
        jm["appColorSpace"] = JSONValue(cfg.appColorSpace);
        jm["targetSpaceOverride"] = JSONValue(cfg.targetSpaceOverride);
        jm["gamutMapping"] = JSONValue(cfg.gamutMapping);
        jm["softProofOutOfGamut"] = JSONValue(cfg.softProofOutOfGamut);
        write(p, JSONValue(jm).toPrettyString() ~ "\n");
    }
    catch (Exception)
    {
    }
}

/// Complete mutable state for a running DUI Designer instance.
final class DesignerAppState
{
    DesignerView view = DesignerView.builder;
    DeepLinkController deepLink;
    SettingsShellState settingsShell;
    RenderPolicy renderPolicy;
    BackdropSettings backdrop;
    DisplayColorProfile displayProfile;
    bool stageSimulatedWallpaper = true;
    BuilderState builder;
    DesignerConfig config;
    State!bool autoCheckUpdates = State!bool(true);
    State!bool verboseLogging = State!bool(false);
    State!bool showWhatsNewAfterUpdate = State!bool(true);
    State!bool whatsNewOpen = State!bool(false);
    State!bool demoVersionMenuOpen = State!bool(false);
    UpdatesDiagnosticsModel updatesModel;
    RegisteredDemoVersion[] localDemoVersions;
    size_t selectedDemoIdx;
    string pinnedProjectDuiVersion;
    string rpcEndpoint;
    bool isDark;
    bool simulateDegradedLoad = false;
    StudioLoadMetricsReport loadMetricsReport;

    /// Host callbacks populated by `win32_host.d` or headless tests.
    void delegate() @trusted onRequestOpenFile;
    void delegate() @trusted onRequestSaveFile;
    void delegate() @trusted onRequestSaveFileAs;
    void delegate() @trusted onRequestExportD;
    void delegate(string text) @trusted onCopyText;
    void delegate(string urlOrPath) @trusted onOpenExternal;
    void delegate() @trusted onCheckUpdates;
    void delegate() @trusted onInstallUpdate;
    void delegate() @trusted onCopyDebugInfo;
    void delegate() @trusted onExportDebugDump;
    void delegate() @trusted onOpenLogFile;
    void delegate() @trusted onOpenLogsFolder;
    void delegate(LaunchSplashConfig cfg) @trusted onLaunchSplashDemo;
    void delegate(string section, string anchor) @trusted onOpenDemo;
    void delegate() @trusted onVerboseChanged;
    void delegate() @trusted onThemeSync;
    void delegate() @trusted onBackdropSync;
    void delegate() @trusted onRequestRebuild;
    void delegate() @trusted onShowWhatsNew;

    this(bool skipConfigDisk = false) @safe
    {
        settingsShell.activeCategoryId = "rendering";
        builder.initWithTemplate("settings_form", true);
        if (!skipConfigDisk)
        {
            config = loadDesignerConfig();
            autoCheckUpdates = config.autoCheckUpdates;
            verboseLogging = config.verboseLogging;
            showWhatsNewAfterUpdate = config.showWhatsNewAfterUpdate;
            backdrop.material = parseBackdropMaterial(config.backdropMaterial, BackdropMaterial.solid);
            backdrop.inAppGlass = config.inAppGlass;
            renderPolicy.color.mode = parseColorManagementMode(config.colorManagementMode);
            renderPolicy.color.appSourceSpace = parseColorSpace(config.appColorSpace);
            renderPolicy.color.targetSpaceOverride = parseColorSpace(config.targetSpaceOverride);
            renderPolicy.color.gamutMapping = parseGamutMapping(config.gamutMapping);
            renderPolicy.color.softProofOutOfGamutWarning = config.softProofOutOfGamut;
            const curVer = activeChangelogVersion();
            if (config.lastSeenChangelogVersion.length
                && config.lastSeenChangelogVersion != curVer
                && config.showWhatsNewAfterUpdate)
            {
                whatsNewOpen = true;
                config.lastSeenChangelogVersion = curVer;
                saveDesignerConfig(config);
            }
        }
        else
        {
            config.lastSeenChangelogVersion = activeChangelogVersion();
        }
        updatesModel.appName = "DUI Designer";
        updatesModel.currentVersion = designerVersion;
        updatesModel.buildId = designerVersion;
        updatesModel.toolkit = "dui " ~ duiVersion ~ " / dew " ~ dewVersion;
        updatesModel.daemonStatus = "standalone";
        updatesModel.releaseNotesUrl = "https://github.com/dlang-supplemental/dui-designer/releases/tag/v" ~ designerVersion;
        if (!skipConfigDisk)
            loadMetricsReport = loadStudioLoadMetricsReport();
    }

    void bindAll(ref DuiApp app) @safe
    {
        app.bind(autoCheckUpdates);
        app.bind(verboseLogging);
        app.bind(showWhatsNewAfterUpdate);
        app.bind(whatsNewOpen);
        app.bind(demoVersionMenuOpen);
        app.bind(settingsShell.globalSearch);
        app.bind(settingsShell.pageSearch);
        onRequestRebuild = () @trusted { app.requestRebuild(); };
    }

    const(RegisteredDemoVersion)* activeDemoTarget() const @safe @nogc pure nothrow
    {
        if (!localDemoVersions.length)
            return null;
        const idx = selectedDemoIdx < localDemoVersions.length ? selectedDemoIdx : 0;
        return &localDemoVersions[idx];
    }

    void selectDemoByPinnedVersion(string pinnedVer) @safe pure nothrow
    {
        pinnedProjectDuiVersion = pinnedVer;
        if (!pinnedVer.length || !localDemoVersions.length)
            return;
        foreach (i, ref v; localDemoVersions)
        {
            if (v.version_ == pinnedVer || v.duiVersion_ == pinnedVer)
            {
                selectedDemoIdx = i;
                return;
            }
        }
    }

    void deepLinkToSetting(string catId, string anchorId) @safe
    {
        view = DesignerView.settings;
        deepLink.jumpTo(anchorId, () @safe {
            settingsShell.selectCategory(catId);
        });
        if (onRequestRebuild !is null)
            onRequestRebuild();
    }

    void persistConfig() @safe
    {
        config.autoCheckUpdates = autoCheckUpdates.value;
        config.verboseLogging = verboseLogging.value;
        config.showWhatsNewAfterUpdate = showWhatsNewAfterUpdate.value;
        config.lastThemeMode = isDark ? "dark" : "light";
        config.backdropMaterial = backdropMaterialId(backdrop.material);
        config.inAppGlass = backdrop.inAppGlass;
        config.colorManagementMode = colorManagementModeId(renderPolicy.color.mode);
        config.appColorSpace = colorSpaceId(renderPolicy.color.appSourceSpace);
        config.targetSpaceOverride = colorSpaceId(renderPolicy.color.targetSpaceOverride);
        config.gamutMapping = gamutMappingId(renderPolicy.color.gamutMapping);
        config.softProofOutOfGamut = renderPolicy.color.softProofOutOfGamutWarning;
        saveDesignerConfig(config);
    }
}
