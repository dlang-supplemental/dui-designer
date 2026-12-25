/// Top-level root composition for DUI Designer: top chrome bar with Open DUI Demo + Local Demo
/// Version Switcher, embedded SettingsShell (Rendering, What's New, Updates & Diagnostics), and status bar.
module dui_designer.ui_root;

import dui;
import dui.render_settings : RenderingSettingsCard;
import dui.settings_shell : SettingsCategorySpec, SettingsChromeActions, SettingsShell;
import dui.updates_diagnostics : UpdatesDiagnosticsActions, UpdatesDiagnosticsSection;
import dui_designer.builder_view : buildBuilderView;
import dui_designer.changelog_data : activeChangelogVersion, designerChangelogReleases;
import dui_designer.designer_splash : designerVersion;
import dui_designer.state;

/// Build revisitable "What's new" cards for DUI Designer.
Widget buildWhatsNewCards(DesignerAppState st) @trusted
{
    Widget[] sections;
    foreach (ref rel; designerChangelogReleases)
    {
        sections ~= hintSurface(
            VStack(
                HStack(VectorIcon(lucideSparkles(), 16), Label("DUI Designer " ~ rel.version_, LabelStyle.caption)).spacing(6).alignItems(AlignItems.Center),
                Label("What's new in " ~ rel.version_, LabelStyle.title2).margin(0),
                Label(rel.summary, LabelStyle.secondary).wrap(true).width(Length.percent(100))
            ).spacing(6).padding(16).width(Length.percent(100)),
            SurfaceRole.listRowSelected, true, 10f
        );

        foreach (ref item; rel.items)
        {
            const(IconGlyph)* ico = lucideSparkles();
            if (item.icon == "layers") ico = lucideLayers();
            else if (item.icon == "terminal") ico = lucideTerminal();
            Widget[] cardKids = [
                HStack(
                    hintSurface(HStack(VectorIcon(ico, 16)).padding(8), SurfaceRole.muted, false, 8f),
                    VStack(
                        Label(item.title, LabelStyle.headline).margin(0),
                        Label(item.body, LabelStyle.secondary).wrap(true).width(Length.percent(100))
                    ).spacing(3).flexGrow(1).alignItems(AlignItems.Stretch)
                ).spacing(12).width(Length.percent(100)).alignItems(AlignItems.Start)
            ];
            if (item.settingTarget.length)
            {
                const target = item.settingTarget;
                cardKids ~= HStack(
                    Spacer(),
                    StyledButton(item.actionLabel.length ? item.actionLabel : "Open this setting",
                        ButtonVariant.bordered, () @safe {
                            st.whatsNewOpen = false;
                            st.deepLinkToSetting("rendering", target);
                        })
                ).width(Length.percent(100));
            }
            sections ~= Card(cardKids);
        }
        const url = rel.fullNotesUrl;
        sections ~= HStack(
            VectorIcon(lucideExternalLink(), 14),
            Hyperlink("Read the full release notes on " ~ rel.fullNotesHost, () @safe {
                if (st.onOpenExternal !is null) st.onOpenExternal(url);
            }, LabelStyle.body, true)
        ).spacing(6).alignItems(AlignItems.Center);
    }
    return VStack(sections).spacing(10).width(Length.percent(100)).alignItems(AlignItems.Stretch);
}

private Widget buildSettingsView(ref DuiApp app, DesignerAppState st) @trusted
{
    static immutable SettingsCategorySpec[] cats = [
        SettingsCategorySpec("rendering", "Rendering", "Font smoothing & 2D vector anti-aliasing.", null, "Filter rendering…"),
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
            SwitchControl(st.showWhatsNewAfterUpdate, "Show What's new automatically after an update"),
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
        body = RenderingSettingsCard(st.renderPolicy, (RenderPolicy next) @safe {
            st.renderPolicy = next;
            app.dew.renderPolicy = next;
            if (st.onRequestRebuild !is null) st.onRequestRebuild();
        }, &st.deepLink, "settings.rendering", 720f);
        break;
    }

    SettingsChromeActions chrome;
    chrome.title = "Settings";
    chrome.appBadge = "DUI Designer " ~ designerVersion;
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

    Widget[] rightBar = [
        IconLabelButton(lucideLayoutGrid(), "DUI Demo", () @safe {
            if (st.onOpenDemo !is null)
                st.onOpenDemo("overview", "");
        }, ButtonVariant.bordered).anchorId("top.open_demo"),
        StyledButton(demoVerLabel, ButtonVariant.plain, () @safe {
            st.demoVersionMenuOpen = !st.demoVersionMenuOpen.value;
            rebuild();
        }).anchorId("top.demo_versions"),
        Separator(true).height(20),
        ThemeToggleButton(st.isDark, () @safe {
            st.isDark = !st.isDark;
            app.theme.setMode(st.isDark ? ThemeMode.dark : ThemeMode.light);
            if (st.onThemeSync !is null) st.onThemeSync();
            rebuild();
        }).anchorId("top.theme_toggle"),
        VectorIconButton(lucideSettings(), () @safe {
            st.view = (st.view == DesignerView.settings) ? DesignerView.builder : DesignerView.settings;
            rebuild();
        }, ButtonVariant.plain, false, 30, 16, SurfaceRole.listRow, "Settings").anchorId("top.settings"),
    ];

    auto topBar = hintSurface(
        HStack(
            HStack(leftBar).spacing(8).alignItems(AlignItems.Center),
            Spacer(),
            HStack(rightBar).spacing(6).alignItems(AlignItems.Center)
        ).paddingXY(14, 6).height(StandardTopBarHeight).width(Length.percent(100)).alignItems(AlignItems.Center),
        SurfaceRole.toolbar, false
    );

    Widget body = (st.view == DesignerView.settings)
        ? buildSettingsView(app, st)
        : buildBuilderView(app, st);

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
        Separator(false),
        body,
        Separator(false),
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

    if (st.whatsNewOpen.value)
    {
        return Dialog(
            st.whatsNewOpen,
            "What's new in DUI Designer " ~ designerVersion,
            ScrollView(buildWhatsNewCards(st)).height(360).width(Length.percent(100)).clipContent(true),
            StyledButton("View in Settings", ButtonVariant.bordered, () @safe {
                st.whatsNewOpen = false;
                st.deepLinkToSetting("whats-new", "settings.updates");
            }),
            StyledButton("Done", ButtonVariant.accent, () @safe {
                st.whatsNewOpen = false;
                rebuild();
            })
        );
    }

    return frame;
}
