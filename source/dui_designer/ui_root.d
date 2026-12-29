/// Top-level root composition for DUI Designer: top chrome bar with Open DUI Demo + Local Demo
/// Version Switcher, embedded SettingsShell (Rendering, What's New, Updates & Diagnostics), and status bar.
module dui_designer.ui_root;

import dui;
import dui.render_settings : RenderingSettingsCard;
import dui.settings_shell : SettingsCategorySpec, SettingsChromeActions, SettingsShell;
import dui.updates_diagnostics : UpdatesDiagnosticsActions, UpdatesDiagnosticsSection;
import dui.whats_new : WhatsNewActions, WhatsNewCards;
import dui.window.whats_new_window : showWhatsNewWindow;
import dui_designer.builder_view : buildBuilderView;
import dui_designer.changelog_data : activeChangelogVersion, designerChangelogReleases;
import dui_designer.designer_splash : designerVersion;
import dui_designer.load_perf_panel : buildLoadPerfView, loadStudioLoadMetricsReport;
import dui_designer.state;

WhatsNewActions designerWhatsNewActions(DesignerAppState st) @trusted
{
    WhatsNewActions acts;
    acts.onOpenUrl = (string url) @safe {
        if (st.onOpenExternal !is null)
            st.onOpenExternal(url);
    };
    acts.onOpenSetting = (string target) @safe {
        st.whatsNewOpen = false;
        st.deepLinkToSetting("rendering", target);
    };
    return acts;
}

void presentDesignerWhatsNewWindow(DesignerAppState st, void* parentHwnd = null) @trusted
{
    st.whatsNewOpen = false;
    showWhatsNewWindow(parentHwnd, "DUI Designer", designerVersion, designerChangelogReleases,
        designerWhatsNewActions(st), st.isDark);
}

/// Build revisitable "What's new" cards for DUI Designer.
Widget buildWhatsNewCards(DesignerAppState st) @trusted
{
    return WhatsNewCards("DUI Designer", designerChangelogReleases, designerWhatsNewActions(st));
}

private Widget buildSettingsView(ref DuiApp app, DesignerAppState st) @trusted
{
    static immutable SettingsCategorySpec[] cats = [
        SettingsCategorySpec("rendering", "Rendering & Color", "Font smoothing, vector AA, color management & glass.", null, "Filter rendering…"),
        SettingsCategorySpec("whats-new", "What's new", "Highlights and release notes for DUI Designer.", null, "Filter highlights…"),
        SettingsCategorySpec("updates", "Updates & Diagnostics", "Version, updates, debug info, and rotating logs.", null, "Filter diagnostics…"),
    ];
    SettingsCategorySpec[] withIcons = cats.dup;
    withIcons[0].icon = lucidePalette();
    withIcons[1].icon = lucideSparkles();
    withIcons[2].icon = lucideRefreshCw();

    Widget body;
    switch (st.settingsShell.activeCategoryId)
    {
    case "whats-new":
        body = VStack(
            HStack(
                SwitchControl(st.showWhatsNewAfterUpdate, "Show What's new automatically after an update"),
                Spacer(),
                StyledButton("Open What's new window", ButtonVariant.bordered, () @safe {
                    if (st.onShowWhatsNew !is null)
                        st.onShowWhatsNew();
                })
            ).spacing(12).width(Length.percent(100)).alignItems(AlignItems.Center),
            buildWhatsNewCards(st)
        ).spacing(12).width(Length.percent(100)).alignItems(AlignItems.Stretch);
        break;
    case "updates":
        UpdatesDiagnosticsActions acts;
        acts.onCheckForUpdates = st.onCheckUpdates;
        acts.onInstallUpdate = st.onInstallUpdate;
        acts.onOpenReleaseNotes = () @safe {
            if (st.onOpenExternal !is null) st.onOpenExternal(st.updatesModel.releaseNotesUrl);
        };
        acts.onCopyDebugInfo = st.onCopyDebugInfo;
        acts.onExportDebugDump = st.onExportDebugDump;
        acts.onOpenLogFile = st.onOpenLogFile;
        acts.onOpenLogsFolder = st.onOpenLogsFolder;
        body = UpdatesDiagnosticsSection(st.updatesModel, acts, st.autoCheckUpdates, st.verboseLogging, &st.deepLink);
        break;
    default:
        body = VStack(
            RenderingSettingsCard(st.renderPolicy, (RenderPolicy next) @safe {
                st.renderPolicy = next;
                app.dew.renderPolicy = next;
                if (st.onRequestRebuild !is null) st.onRequestRebuild();
            }, &st.deepLink, "settings.rendering", 720f),
            ColorManagementSettingsCard(st.renderPolicy.color, st.displayProfile, (ColorManagementPolicy next) @safe {
                st.renderPolicy.color = next;
                app.dew.renderPolicy = st.renderPolicy;
                st.persistConfig();
                if (st.onRequestRebuild !is null) st.onRequestRebuild();
            }, &st.deepLink, "settings.color", 720f),
            BackdropSettingsCard(st.backdrop, (BackdropSettings next) @safe {
                st.backdrop = next;
                st.persistConfig();
                if (st.onBackdropSync !is null) st.onBackdropSync();
                if (st.onRequestRebuild !is null) st.onRequestRebuild();
            }, null, 720f)
        ).spacing(12).width(Length.percent(100)).alignItems(AlignItems.Stretch);
        break;
    }

    SettingsChromeActions chrome;
    chrome.title = "Settings";
    chrome.appBadge = "";
    chrome.onBack = () @safe {
        st.view = DesignerView.builder;
        if (st.onRequestRebuild !is null) st.onRequestRebuild();
    };
    return SettingsShell(withIcons, st.settingsShell, body, chrome,
        (string) @safe { if (st.onRequestRebuild !is null) st.onRequestRebuild(); },
        null, 224f, true, true);
}

/// Build the complete root widget tree for `DUI Designer`.
Widget buildDesignerRoot(ref DuiApp app, DesignerAppState st) @trusted
{
    void rebuild() @safe
    {
        if (st.onRequestRebuild !is null)
            st.onRequestRebuild();
    }

    const activeDemo = st.activeDemoTarget();
    const demoVerLabel = activeDemo !is null ? ("v" ~ activeDemo.version_) : "Demo";

    Widget[] leftBar = [
        VectorIcon(lucideWrench(), 18),
        Label("DUI Designer", LabelStyle.title3).margin(0),
        Badge("v" ~ designerVersion, BadgeVariant.outline),
    ];
    if (st.pinnedProjectDuiVersion.length)
        leftBar ~= Badge("Project dui " ~ st.pinnedProjectDuiVersion, BadgeVariant.accent);

    const slowLoadCount = st.loadMetricsReport.slowZoneCount();
    const loadPerfLabel = slowLoadCount > 0 ? "Load Perf (" ~ (() @trusted { import std.conv : to; return to!string(slowLoadCount); })() ~ ")" : "Load Perf";
    Widget[] rightBar = [
        IconLabelButton(lucideActivity(), loadPerfLabel, () @safe {
            st.loadMetricsReport = loadStudioLoadMetricsReport();
            st.view = (st.view == DesignerView.loadPerf) ? DesignerView.builder : DesignerView.loadPerf;
            rebuild();
        }, slowLoadCount > 0 ? ButtonVariant.destructive : ButtonVariant.bordered).margin(0).anchorId("top.load_perf"),
        IconLabelButton(lucideLayoutGrid(), "DUI Demo", () @safe {
            if (st.onOpenDemo !is null)
                st.onOpenDemo("overview", "");
        }, ButtonVariant.bordered).margin(0).anchorId("top.open_demo"),
        StyledButton(demoVerLabel, ButtonVariant.bordered, () @safe {
            st.demoVersionMenuOpen = !st.demoVersionMenuOpen.value;
            rebuild();
        }).height(30).margin(0).anchorId("top.demo_versions"),
        Separator(true).height(20),
        ThemeToggleButton(st.isDark, () @safe {
            st.isDark = !st.isDark;
            app.theme.setMode(st.isDark ? ThemeMode.dark : ThemeMode.light);
            if (st.onThemeSync !is null) st.onThemeSync();
            rebuild();
        }).margin(0).anchorId("top.theme_toggle"),
        VectorIconButton(lucideSettings(), () @safe {
            st.view = (st.view == DesignerView.settings) ? DesignerView.builder : DesignerView.settings;
            rebuild();
        }, ButtonVariant.plain, false, 30, 16, SurfaceRole.listRow, "Settings").margin(0).anchorId("top.settings"),
    ];

    auto topBar = hintSurface(
        HStack(
            HStack(leftBar).spacing(8).alignItems(AlignItems.Center),
            Spacer(),
            HStack(rightBar).spacing(6).alignItems(AlignItems.Center)
        ).paddingXY(14, 6).height(StandardTopBarHeight).width(Length.percent(100)).alignItems(AlignItems.Center),
        SurfaceRole.toolbar, false
    );

    Widget body;
    if (st.view == DesignerView.settings)
        body = buildSettingsView(app, st);
    else if (st.view == DesignerView.loadPerf)
        body = buildLoadPerfView(
            st.loadMetricsReport,
            () @safe {
                st.loadMetricsReport = loadStudioLoadMetricsReport();
                rebuild();
            },
            (string url) @safe {
                if (st.onOpenExternal !is null)
                    st.onOpenExternal(url);
            },
            () @safe {
                st.view = DesignerView.builder;
                rebuild();
            }
        );
    else
        body = buildBuilderView(app, st);

    Widget statusBar = StatusBar(
        HStack(
            StatusLed(st.rpcEndpoint.length ? UiStatus.running : UiStatus.neutral),
            Label(st.rpcEndpoint.length ? ("Designer RPC: " ~ st.rpcEndpoint) : "Designer RPC: disabled", LabelStyle.tertiary),
            st.builder.statusMessage.length
                ? Label("· " ~ st.builder.statusMessage, LabelStyle.tertiary)
                : Container().width(0)
        ).spacing(6).alignItems(AlignItems.Center),
        HStack(
            Label("Demo: " ~ demoVerLabel, LabelStyle.tertiary),
            Label("·", LabelStyle.tertiary),
            Label(st.isDark ? "Dark" : "Light", LabelStyle.tertiary),
            Label("·", LabelStyle.tertiary),
            Label("dew " ~ dewVersion, LabelStyle.tertiary)
        ).spacing(6).alignItems(AlignItems.Center)
    );

    auto frame = VStack(
        topBar,
        FlushSeparator(false),
        body,
        FlushSeparator(false),
        statusBar
    ).spacing(0).width(Length.percent(100)).height(Length.percent(100)).alignItems(AlignItems.Stretch);

    if (st.demoVersionMenuOpen.value)
    {
        Widget[] rows;
        rows ~= Label("Select which locally installed DUI Demo version opens when launching Demo or clicking 'View in DUI Demo'.",
            LabelStyle.secondary).wrap(true).width(Length.percent(100));

        if (!st.localDemoVersions.length)
        {
            rows ~= Card(Label("No local dui-demo executable found. Install DUI Demo or set $DUI_DEMO_PATHS.", LabelStyle.secondary).wrap(true));
        }
        else
        {
            foreach (i, v; st.localDemoVersions)
            {
                const idx = i;
                const bool isSel = (i == st.selectedDemoIdx);
                const bool isPin = st.pinnedProjectDuiVersion.length
                    && (v.version_ == st.pinnedProjectDuiVersion || v.duiVersion_ == st.pinnedProjectDuiVersion);
                Widget[] tags = [
                    Label("v" ~ v.version_, LabelStyle.headline).margin(0),
                    Badge(v.source, isSel ? BadgeVariant.accent : BadgeVariant.outline),
                ];
                if (isPin)
                    tags ~= Badge("project pin", BadgeVariant.accent);
                tags ~= v.supportsDeepLinks
                    ? Badge("deep-links", BadgeVariant.secondary)
                    : Badge("legacy", BadgeVariant.outline);

                rows ~= Card(
                    HStack(
                        VStack(
                            HStack(tags).spacing(6).flexWrap(FlexWrap.Wrap).alignItems(AlignItems.Center),
                            Label(v.exePath, LabelStyle.caption).wrap(true).width(Length.percent(100))
                        ).spacing(2).flexGrow(1).minWidth(0),
                        isSel
                            ? StatusTag("Selected", UiStatus.active)
                            : StyledButton("Use", ButtonVariant.bordered, () @safe {
                                st.selectedDemoIdx = idx;
                                st.demoVersionMenuOpen = false;
                                rebuild();
                            })
                    ).spacing(10).width(Length.percent(100)).alignItems(AlignItems.Center)
                );
            }
        }

        return Dialog(
            st.demoVersionMenuOpen,
            "Local DUI Demo Versions",
            ScrollView(VStack(rows).spacing(8).width(Length.percent(100)).alignItems(AlignItems.Stretch))
                .height(260).width(Length.percent(100)).clipContent(true),
            StyledButton("Open Selected Demo", ButtonVariant.accent, () @safe {
                st.demoVersionMenuOpen = false;
                if (st.onOpenDemo !is null)
                    st.onOpenDemo("overview", "");
                rebuild();
            }),
            StyledButton("Close", ButtonVariant.bordered, () @safe {
                st.demoVersionMenuOpen = false;
                rebuild();
            })
        );
    }

    return frame;
}
