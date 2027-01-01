/// Entry point for DUI Designer — standalone Craft-style visual UI designer for DUI
/// with live Protobuf/gRPC RPC, project-pinned DUI Demo version detection, and cross-launch.
module app;

import app_essentials;
import dew;
import dew.inspect : auditLayout;
import dui;
import dui.probe : DuiProbeBridge;
import dui.updates_diagnostics : UpdatesDiagnosticsModel;
import dui.window.demo_registry : currentDuiPlatformTriplet, detectProjectPinnedDuiVersion,
    discoverLocalDemoVersions, launchDemoVersion, RegisteredDemoVersion;
import dui_designer.builder_io : inferDocFormat, loadDocumentFromFile, saveDocumentToFile;
import dui_designer.builder_model : BuilderDocument;
import dui_designer.builder_rpc;
import dui_designer.designer_splash : designerVersion, makeDuiDesignerSplashConfig;
import dui_designer.state;
import dui_designer.ui_root : buildDesignerRoot, presentDesignerWhatsNewWindow;
import std.conv : to;
import std.file : exists, mkdirRecurse, write;
import std.path : buildPath;
import std.stdio : stderr, writeln;
import std.string : startsWith, strip, toLower;
import dui.cli_launch : CliLaunchSpec;
import dui.window.cli_launch_window : cliLaunchNoticeFlag, runCliWithLaunchWindow;
import tgc.gcobj;

version (Windows)
{
    version (DuiDesignerWindowed)
    {
        import dui_designer.win32_host : attachParentConsoleForCli, renderOffscreenPng, Win32DesignerHost;
        enum bool useWin32Host = true;
    }
    else
        enum bool useWin32Host = false;
}
else
    enum bool useWin32Host = false;

private void projectSnapshot(UpdatesDiagnosticsModel* model, const ref UpdatesDiagnosticsSnapshot snap) @safe
{
    model.appName = snap.appName;
    model.currentVersion = snap.currentVersion;
    model.buildId = snap.buildId;
    model.installChannel = snap.installChannel;
    model.updatePolicy = snap.updatePolicy;
    model.updateStatus = snap.updateStatus;
    model.statusMessage = snap.statusMessage;
    model.latestVersion = snap.latestVersion;
    model.managedCommand = snap.managedCommand;
    model.releaseNotesUrl = snap.releaseNotesUrl;
    model.canApply = snap.canApply;
    model.busy = snap.busy;
    model.osVersion = snap.osVersion;
    model.toolkit = snap.toolkit;
    model.daemonStatus = snap.daemonStatus;
    model.configDir = snap.configDir;
    model.dataDir = snap.dataDir;
    model.executablePath = snap.executablePath;
    model.logFilePath = snap.logFilePath;
    model.logsDir = snap.logsDir;
}

private AppEssentials initEssentials(DesignerAppState st) @trusted
{
    BuildInfo info;
    info.appId = "dui-designer";
    info.appName = "DUI Designer";
    info.appVersion = designerVersion;
    info.buildId = designerVersion;
    info.toolkit = "dui " ~ duiVersion ~ " / dew " ~ dewVersion;
    info.repoSlug = "dlang-supplemental/dui-designer";
    info.wingetId = "DlangSupplemental.DuiDesigner";
    info.feedUrl = "https://github.com/dlang-supplemental/dui-designer/releases/latest/download/latest.json";

    auto mgr = new AppEssentials(info, st.verboseLogging.value);
    mgr.extraDebugFieldsProvider = () {
        string[string] extra;
        extra["RPC Endpoint"] = st.rpcEndpoint.length ? st.rpcEndpoint : "disabled";
        extra["Builder Nodes"] = to!string(st.builder.doc.nodes.length);
        extra["Local Demo Versions"] = to!string(st.localDemoVersions.length);
        extra["Pinned DUI"] = st.pinnedProjectDuiVersion.length ? st.pinnedProjectDuiVersion : "none";
        return extra;
    };
    auto snap = mgr.snapshot();
    projectSnapshot(&st.updatesModel, snap);

    st.onCopyText = (string text) @trusted { copyTextToClipboard(text); };
    st.onOpenExternal = (string urlOrPath) @trusted { openPathExternal(urlOrPath); };
    st.onCopyDebugInfo = () @trusted {
        const ok = mgr.copyDebugInfo();
        st.updatesModel.feedbackMessage = ok ? "Copied redacted debug report to clipboard." : "Clipboard copy failed.";
        if (st.onRequestRebuild !is null) st.onRequestRebuild();
    };
    st.onExportDebugDump = () @trusted {
        try
        {
            const path = mgr.exportDebugDumpFile();
            st.updatesModel.feedbackMessage = "Exported debug dump: " ~ path;
        }
        catch (Exception ex)
        {
            st.updatesModel.feedbackMessage = "Debug dump failed: " ~ ex.msg;
        }
        if (st.onRequestRebuild !is null) st.onRequestRebuild();
    };
    st.onOpenLogFile = () @trusted { mgr.openLogFile(); };
    st.onOpenLogsFolder = () @trusted { mgr.openLogsFolder(); };
    st.onCheckUpdates = () @trusted {
        import core.thread : Thread;
        st.updatesModel.busy = true;
        st.updatesModel.statusMessage = "Checking release feed…";
        if (st.onRequestRebuild !is null) st.onRequestRebuild();
        auto t = new Thread(() @trusted {
            auto s = mgr.checkForUpdates();
            projectSnapshot(&st.updatesModel, s);
            if (st.onRequestRebuild !is null) st.onRequestRebuild();
        });
        t.isDaemon = true;
        t.start();
    };
    st.onInstallUpdate = () @trusted {
        import core.thread : Thread;
        auto t = new Thread(() @trusted {
            auto s = mgr.installUpdate();
            projectSnapshot(&st.updatesModel, s);
            if (st.onRequestRebuild !is null) st.onRequestRebuild();
        });
        t.isDaemon = true;
        t.start();
    };
    st.onVerboseChanged = () @trusted {
        mgr.setVerboseLogging(st.verboseLogging.value);
        st.persistConfig();
    };
    return mgr;
}

private void printHelp() @trusted
{
    writeln("DUI Designer ", designerVersion, " — Craft-style visual UI designer for DUI");
    writeln();
    writeln("Usage:");
    writeln("  dui-designer [options]");
    writeln("  dui-designer rpc <verb> [--endpoint=<uri>] [--json] ...");
    writeln();
    writeln("Options:");
    writeln("  --open=<path>        Open .dui.kdl, .kdl, .json, or .d file directly in Designer");
    writeln("  --no-save-prompt     Silence the >6-edit save prompt on new unsaved designs");
    writeln("  --no-splash          Skip the artistic launch splash overlay at startup");
    writeln("  --splash-ms=<ms>     Minimum visible duration for launch splash (default: 900)");
    writeln("  --rpc=<uri>          Designer RPC endpoint (default: ", defaultBuilderEndpoint, ")");
    writeln("  --no-rpc             Disable background Designer RPC listener");
    writeln("  --self-test          Run headless UI + layout audit + RPC smoke test");
    writeln("  --dump-shots=<dir>   Render Light/Dark PNG screenshots and exit");
    writeln("  --version            Print version and exit");
    writeln("  --help               Show this help text and exit");
}

private int runSelfTest() @trusted
{
    writeln("DUI Designer ", designerVersion, " self-test (headless, 1280x820)");
    auto st = new DesignerAppState(true);
    st.builder.silenceSavePrompt = false;
    st.localDemoVersions = [
        RegisteredDemoVersion(duiVersion, duiVersion, currentDuiPlatformTriplet(), "dui-demo", true, "bundled"),
        RegisteredDemoVersion("0.6.2", "0.6.2", currentDuiPlatformTriplet(), "dui-demo-0.6.2", false, "snapshot"),
    ];
    st.pinnedProjectDuiVersion = duiVersion;

    DuiApp app;
    st.bindAll(app);
    app.init((ref UiBuilder ui) @safe => buildDesignerRoot(app, st), new SoftwareBackend(1280, 820));
    app.dew.resize(1280, 820);

    size_t failures = 0;
    size_t layoutIssues = 0;

    void checkScreen(string label) @trusted
    {
        app.requestRebuild();
        app.frame();
        auto issues = auditLayout(app.dew.ui.store, app.dew.root, app.dew.list);
        if (issues.length)
        {
            writeln("WARN  ", label, " (", app.dew.ui.store.length, " nodes, ", issues.length, " layout issue(s))");
            foreach (ref iss; issues)
                writeln("      - ", iss.kind, " [", iss.nodeKind, "] \"", iss.text, "\" overflow=", iss.overflowPx, "px ", iss.detail);
            layoutIssues += issues.length;
        }
        else
        {
            writeln("ok    ", label, " (", app.dew.ui.store.length, " nodes)");
        }
    }

    st.view = DesignerView.builder;
    st.builder.initWithTemplate("settings_form", true);
    checkScreen("Designer › Edit (settings_form, light)");
    app.theme.reset(ThemeMode.dark);
    st.isDark = true;
    checkScreen("Designer › Edit (settings_form, dark)");
    app.theme.reset(ThemeMode.light);
    st.isDark = false;

    st.builder.previewMode = true;
    checkScreen("Designer › Preview");
    st.builder.previewMode = false;
    st.builder.stageTab = "code";
    checkScreen("Designer › Code (.dui.kdl)");
    st.builder.stageTab = "canvas";

    st.builder.initWithTemplate("splash", true);
    checkScreen("Designer › Splash Template");

    st.demoVersionMenuOpen = true;
    checkScreen("Designer › Local Demo Version Picker");
    st.demoVersionMenuOpen = false;

    st.view = DesignerView.settings;
    st.settingsShell.selectCategory("rendering");
    checkScreen("Designer › Settings (Rendering)");
    st.settingsShell.selectCategory("whats-new");
    checkScreen("Designer › Settings (What's New)");
    st.settingsShell.selectCategory("updates");
    checkScreen("Designer › Settings (Updates & Diagnostics)");

    // Live RPC mutations + >6-edit save prompt trigger
    st.view = DesignerView.builder;
    st.builder.initWithTemplate("blank", true);
    auto svc = new BuilderRpcService(st, &app);
    DuiProbeBridge probe;
    probe.app = &app;
    auto rpcHost = new DuiDemoRpcHost(svc, probe.makeService());
    rpcHost.start("mem://dui-designer-selftest");
    scope (exit) rpcHost.stop();
    st.rpcEndpoint = "mem://dui-designer-selftest";

    auto client = new BuilderRpcClient("mem://dui-designer-selftest");
    foreach (i; 0 .. 7)
    {
        AddNodeRequest req;
        req.parentId = "ROOT";
        req.type = i == 0 ? "Badge" : "Label";
        req.props = [PropEntry("text", "RPC Node " ~ to!string(i))];
        BuilderMutationResponse mr;
        auto r = client.addNode(req, mr);
        if (!r.isOk || !mr.ok)
        {
            writeln("FAIL  RPC AddNode ", i, ": ", r.message, " ", mr.message);
            failures++;
        }
    }
    if (!st.builder.savePromptOpen)
    {
        writeln("FAIL  Save prompt did not open after 7 edits on new unsaved design");
        failures++;
    }
    else
    {
        checkScreen("Designer › Save Prompt (>6 edits)");
    }

    st.builder.silenceSavePrompt = true;
    st.builder.initWithTemplate("dashboard", true);
    foreach (i; 0 .. 8)
        st.builder.addNode("ROOT", "Badge");
    if (st.builder.savePromptOpen)
    {
        writeln("FAIL  --no-save-prompt failed to suppress save prompt");
        failures++;
    }
    checkScreen("Designer › Dashboard (silenced prompt)");

    writeln("SELF-TEST DONE: ", failures, " failure(s), ", layoutIssues, " layout issue(s)");
    return (failures == 0 && layoutIssues == 0) ? 0 : 1;
}

private int runDumpShots(string outDir) @trusted
{
    if (!exists(outDir))
        mkdirRecurse(outDir);

    auto st = new DesignerAppState(true);
    st.localDemoVersions = [
        RegisteredDemoVersion(duiVersion, duiVersion, currentDuiPlatformTriplet(), "dui-demo", true, "bundled"),
    ];
    DuiApp app;
    st.bindAll(app);
    app.init((ref UiBuilder ui) @safe => buildDesignerRoot(app, st), new SoftwareBackend(1280, 820));

    bool ok = true;
    void shoot(string name, bool dark) @trusted
    {
        st.isDark = dark;
        app.theme.reset(dark ? ThemeMode.dark : ThemeMode.light);
        const path = buildPath(outDir, name ~ (dark ? "-dark.png" : "-light.png"));
        static if (useWin32Host)
        {
            if (renderOffscreenPng(app, 1280, 820, path))
                writeln("wrote ", path);
            else
            {
                stderr.writeln("failed ", path);
                ok = false;
            }
        }
        else
        {
            import dew.screenshot : encodeRgbaToPng;
            app.dew.resize(1280, 820);
            app.requestRebuild();
            app.frame();
            auto sw = cast(SoftwareBackend) app.dew.backend;
            ubyte[] rgba;
            uint w, h;
            if (sw !is null && sw.captureRgba(rgba, w, h))
            {
                write(path, encodeRgbaToPng(rgba, w, h));
                writeln("wrote ", path);
            }
        }
    }

    st.view = DesignerView.builder;
    st.builder.initWithTemplate("settings_form", true);
    st.backdrop.material = BackdropMaterial.solid;
    shoot("01-designer-edit", false);
    shoot("01-designer-edit", true);

    st.backdrop.material = BackdropMaterial.glass;
    st.stageSimulatedWallpaper = true;
    shoot("02-designer-glass-wallpaper", false);
    shoot("02-designer-glass-wallpaper", true);
    st.backdrop.material = BackdropMaterial.solid;

    st.displayProfile = probeWindowDisplayColorProfile(null, true);
    st.view = DesignerView.settings;
    st.settingsShell.selectCategory("rendering");
    shoot("03-designer-settings", false);
    shoot("03-designer-settings", true);
    return ok ? 0 : 1;
}

int main(string[] args)
{
    CliLaunchSpec spec;
    spec.toolName = "DUI Designer";
    spec.designatedGuiTitle = "DUI Designer " ~ designerVersion;
    if (args.length > 1 && args[1] == cliLaunchNoticeFlag)
        return runCliWithLaunchWindow(spec, () => 0);

    static if (useWin32Host)
    {
        if (args.length > 1)
            attachParentConsoleForCli();
    }

    if (args.length > 1 && args[1] == "rpc")
        return runCliWithLaunchWindow(spec, () => runRpcCli(args[2 .. $]));
    if (designerCliOnly(args))
        return runCliWithLaunchWindow(spec, () => runDesignerMain(args));
    return runDesignerMain(args);
}

private bool designerCliOnly(string[] args)
{
    foreach (a; args[1 .. $])
    {
        if (a == "--version" || a == "-V" || a == "--help" || a == "-h" || a == "--self-test"
            || a == "--dump-shots" || a.startsWith("--dump-shots="))
            return true;
    }
    return false;
}

int runDesignerMain(string[] args)
{
    string openPath;
    string rpcUri = defaultBuilderEndpoint;
    bool disableRpc;
    bool noSavePrompt;
    bool noSplash;
    uint splashMinMs = 900;
    bool selfTest;
    string dumpShotsDir;

    for (size_t i = 1; i < args.length; i++)
    {
        const a = args[i];
        if (a == "--version" || a == "-V")
        {
            writeln("dui-designer ", designerVersion, " (dui ", duiVersion, ", dew ", dewVersion, ")");
            return 0;
        }
        else if (a == "--help" || a == "-h")
        {
            printHelp();
            return 0;
        }
        else if (a == "--self-test")
            selfTest = true;
        else if (a == "--no-save-prompt")
            noSavePrompt = true;
        else if (a == "--no-splash")
            noSplash = true;
        else if (a.startsWith("--splash-ms="))
        {
            try splashMinMs = to!uint(a[12 .. $].strip);
            catch (Exception) {}
        }
        else if (a == "--no-rpc")
            disableRpc = true;
        else if (a.startsWith("--open="))
            openPath = a[7 .. $].strip;
        else if (a.startsWith("--rpc="))
            rpcUri = a[6 .. $].strip;
        else if (a.startsWith("--dump-shots="))
            dumpShotsDir = a[13 .. $].strip;
        else if (a == "--dump-shots" && i + 1 < args.length)
            dumpShotsDir = args[++i].strip;
        else
        {
            stderr.writeln("Unknown argument: ", a);
            printHelp();
            return 1;
        }
    }

    if (selfTest)
        return runSelfTest();
    if (dumpShotsDir.length)
        return runDumpShots(dumpShotsDir);

    auto st = new DesignerAppState(false);
    st.builder.silenceSavePrompt = noSavePrompt;
    st.localDemoVersions = discoverLocalDemoVersions();

    if (openPath.length)
    {
        BuilderDocument loaded;
        string fmt, err;
        if (loadDocumentFromFile(openPath, loaded, fmt, err))
        {
            st.builder.doc = loaded;
            st.builder.history.clear();
            st.builder.selectedId = loaded.rootId;
            st.builder.filePath = openPath;
            st.builder.isNewUnsaved = false;
            st.builder.unsavedChangeCount = 0;
            st.builder.statusMessage = "Opened " ~ openPath;
        }
        else
        {
            stderr.writeln("Failed to open ", openPath, ": ", err);
            st.builder.statusMessage = err;
        }
        const pinned = detectProjectPinnedDuiVersion(openPath);
        if (pinned.length)
            st.selectDemoByPinnedVersion(pinned);
    }

    DuiApp app;
    st.bindAll(app);

    if (st.config.lastThemeMode == "dark")
        st.isDark = true;
    else if (st.config.lastThemeMode == "light")
        st.isDark = false;
    else
        st.isDark = systemPrefersDark();

    static if (useWin32Host)
    {
        if (!noSplash)
        {
            loadDuiDefaultFonts();
            beginLaunchSplash(makeDuiDesignerSplashConfig(st.isDark));
        }
    }

    auto ess = initEssentials(st);

    updateLaunchSplash(0.35f, "Building studio UI…");
    app.init((ref UiBuilder ui) @safe => buildDesignerRoot(app, st));
    app.dew.renderPolicy = st.renderPolicy;
    app.theme.reset(st.isDark ? ThemeMode.dark : ThemeMode.light);

    auto rpcSvc = new BuilderRpcService(st, &app);
    DuiProbeBridge probe;
    probe.app = &app;
    DuiDemoRpcHost rpcHost;

    if (!disableRpc)
    {
        updateLaunchSplash(0.65f, "Starting Designer RPC…");
        try
        {
            rpcHost = new DuiDemoRpcHost(rpcSvc, probe.makeService());
            st.rpcEndpoint = rpcHost.start(rpcUri);
            ess.logger.info("Designer RPC listening on " ~ st.rpcEndpoint);
        }
        catch (Exception ex)
        {
            ess.logger.warn("Designer RPC failed to start on " ~ rpcUri ~ ": " ~ ex.msg);
            st.rpcEndpoint = "";
        }
    }
    scope (exit)
    {
        if (rpcHost !is null)
            rpcHost.stop();
        st.persistConfig();
    }

    static if (useWin32Host)
    {
        auto host = new Win32DesignerHost(&app);
        host.activeBackdrop = st.backdrop;
        host.onDisplayProfileChanged = (DisplayColorProfile p) @trusted {
            st.displayProfile = p;
        };
        rpcSvc.uiMarshal = &host.marshalSync;
        st.onThemeSync = () @trusted { host.syncBackdrop(st.backdrop, st.isDark); st.persistConfig(); };
        st.onBackdropSync = () @trusted { host.syncBackdrop(st.backdrop, st.isDark); st.persistConfig(); };
        st.onRequestRebuild = () @trusted { app.requestRebuild(); host.invalidate(); };
        st.onOpenDemo = (string section, string anchor) @trusted {
            auto target = st.activeDemoTarget();
            if (target is null)
            {
                st.builder.statusMessage = "No local dui-demo executable found.";
                app.requestRebuild();
                host.invalidate();
                return;
            }
            if (!launchDemoVersion(*target, section, anchor, st.isDark ? "dark" : "light", false))
            {
                st.builder.statusMessage = "Failed to launch dui-demo " ~ target.version_;
                app.requestRebuild();
                host.invalidate();
            }
        };
        st.onLaunchSplashDemo = (LaunchSplashConfig cfg) @trusted {
            import core.thread : Thread;
            import core.time : msecs;
            auto runCfg = cfg;
            runCfg.maxLifetimeMs = 4500;
            beginLaunchSplash(runCfg);
            auto t = new Thread(() @trusted {
                Thread.sleep(750.msecs);
                updateLaunchSplash(cfg.progress >= 0 ? 0.35f : -1.0f, "Loading resources…");
                Thread.sleep(850.msecs);
                updateLaunchSplash(cfg.progress >= 0 ? 0.78f : -1.0f, "Finalizing view…");
                Thread.sleep(850.msecs);
                updateLaunchSplash(1.0f, "Ready");
                Thread.sleep(250.msecs);
                endLaunchSplash(0);
            });
            t.isDaemon = true;
            t.start();
        };
        st.onRequestOpenFile = () @trusted {
            const path = host.openFileDialog();
            if (!path.length) return;
            BuilderDocument doc;
            string fmt, err;
            if (loadDocumentFromFile(path, doc, fmt, err))
            {
                st.builder.doc = doc;
                st.builder.history.clear();
                st.builder.selectedId = doc.rootId;
                st.builder.filePath = path;
                st.builder.isNewUnsaved = false;
                st.builder.unsavedChangeCount = 0;
                st.builder.savePromptOpen = false;
                st.builder.statusMessage = "Opened " ~ path;
                const pinned = detectProjectPinnedDuiVersion(path);
                if (pinned.length)
                    st.selectDemoByPinnedVersion(pinned);
            }
            else
                st.builder.statusMessage = err;
            app.requestRebuild();
            host.invalidate();
        };
        st.onRequestSaveFile = () @trusted {
            string path = st.builder.filePath;
            if (!path.length)
                path = host.saveFileDialog("design.dui.kdl");
            if (!path.length) return;
            string err;
            if (saveDocumentToFile(st.builder.doc, path, inferDocFormat(path), err))
                st.builder.markSaved(path);
            else
                st.builder.statusMessage = err;
            app.requestRebuild();
            host.invalidate();
        };
        st.onRequestSaveFileAs = () @trusted {
            const path = host.saveFileDialog("design.dui.kdl");
            if (!path.length) return;
            string err;
            if (saveDocumentToFile(st.builder.doc, path, inferDocFormat(path), err))
                st.builder.markSaved(path);
            else
                st.builder.statusMessage = err;
            app.requestRebuild();
            host.invalidate();
        };
        st.onRequestExportD = () @trusted {
            const path = host.saveFileDialog("screen.d", "Export Pure D Source");
            if (!path.length) return;
            string err;
            if (saveDocumentToFile(st.builder.doc, path, "d", err))
                st.builder.statusMessage = "Exported Pure D to " ~ path;
            else
                st.builder.statusMessage = err;
            app.requestRebuild();
            host.invalidate();
        };
        host.onSaveShortcut = st.onRequestSaveFile;
        host.onUndoShortcut = () @trusted { st.builder.undo(); app.requestRebuild(); };
        host.onRedoShortcut = () @trusted { st.builder.redo(); app.requestRebuild(); };

        updateLaunchSplash(0.92f, "Presenting studio…");
        if (!host.create("DUI Designer " ~ designerVersion, 1280, 820))
        {
            endLaunchSplash(0);
            stderr.writeln("Failed to create Win32 window.");
            return 1;
        }
        st.onShowWhatsNew = () @trusted { presentDesignerWhatsNewWindow(st, cast(void*) host.hwnd); };
        if (st.whatsNewOpen.value)
            presentDesignerWhatsNewWindow(st, cast(void*) host.hwnd);
        if (!noSplash)
            endLaunchSplash(splashMinMs);
        return host.runMessageLoop();
    }
    else
    {
        writeln("DUI Designer ", designerVersion, " (headless build). Use --self-test, --dump-shots=<dir>, or `rpc`.");
        return 0;
    }
}
