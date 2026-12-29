/// Load Performance Advisory panel for DUI Designer.
///
/// Automatically reads `.dui/load-metrics.kdl` (or `$DUI_LOAD_METRICS_PATH`) so developers
/// immediately see slow data zones, dependency-graph invalidations, VCS report URL status,
/// and a live preview of the contextualized loading screen inside the Studio.
///
/// Intentionally uses only stdlib + stock `dui ~>0.8.4` widgets so `dui-designer` stays
/// registry-safe prior to the next `dui` release.
module dui_designer.load_perf_panel;

import dui;
import std.conv : to;
import std.file : exists, readText;
import std.path : buildNormalizedPath, buildPath, dirName;
import std.process : environment;
import std.string : indexOf, splitLines, startsWith, strip;

struct StudioLoadZoneEntry
{
    string zoneId;
    string label;
    string subtreeHash;
    string lastInvalidatedFrom;
    bool needsRemeasure;
    bool archived;
    bool hasExplicitLoader;
    uint sampleCount;
    uint slowCount;
    uint lastMs;
    uint meanMs;
    uint medianMs;
    uint madMs;
    uint p95Ms;
    uint maxMs;
    string lastAnomaly;
    string[] lastSteps;
}

struct StudioLoadMetricsReport
{
    string sourcePath;
    bool found;
    string appName;
    bool vcsAllowed = true;
    string repoUrl;
    string issuesUrl;
    StudioLoadZoneEntry[] zones;

    uint slowZoneCount(uint slowThresholdMs = 1000, uint minSamples = 3) const @safe @nogc pure nothrow
    {
        uint count = 0;
        foreach (ref z; zones)
            if (!z.archived && !z.needsRemeasure && z.sampleCount >= minSamples
                && (z.p95Ms >= slowThresholdMs || z.medianMs >= slowThresholdMs))
                count++;
        return count;
    }

    uint invalidatedZoneCount() const @safe @nogc pure nothrow
    {
        uint count = 0;
        foreach (ref z; zones)
            if (!z.archived && z.needsRemeasure)
                count++;
        return count;
    }

    uint archivedZoneCount() const @safe @nogc pure nothrow
    {
        uint count = 0;
        foreach (ref z; zones)
            if (z.archived)
                count++;
        return count;
    }
}

private string unquote(string raw) @safe pure nothrow
{
    auto s = raw.strip;
    if (s.length >= 2 && s[0] == '"' && s[$ - 1] == '"')
        return s[1 .. $ - 1];
    return s;
}

private uint parseU(string s) @safe pure nothrow
{
    auto t = s.strip;
    if (!t.length)
        return 0;
    ulong v = 0;
    foreach (char c; t)
    {
        if (c < '0' || c > '9')
            return 0;
        v = v * 10 + (c - '0');
        if (v > uint.max)
            return uint.max;
    }
    return cast(uint) v;
}

private string fmtMs(uint ms) @safe pure
{
    if (ms < 1000)
        return to!string(ms) ~ "ms";
    const uint tenths = (ms + 50) / 100;
    return to!string(tenths / 10) ~ "." ~ to!string(tenths % 10) ~ "s";
}

private string[] splitQuotedList(string s) @safe pure nothrow
{
    string[] res;
    auto t = s.strip;
    bool inQ = false;
    size_t start = 0;
    for (size_t i = 0; i < t.length; i++)
    {
        if (t[i] == '"')
            inQ = !inQ;
        else if (!inQ && t[i] == ',')
        {
            auto part = unquote(t[start .. i]);
            if (part.length)
                res ~= part;
            start = i + 1;
        }
    }
    if (start < t.length)
    {
        auto part = unquote(t[start .. $]);
        if (part.length)
            res ~= part;
    }
    return res;
}

/// Parse `.dui/load-metrics.kdl` text into a Studio report model.
StudioLoadMetricsReport parseStudioLoadMetricsKdl(string text, string sourcePath = "") @safe pure nothrow
{
    StudioLoadMetricsReport r;
    r.sourcePath = sourcePath;
    r.found = true;

    enum Sec : ubyte { root, vcs, zone, other }
    Sec sec = Sec.root;
    size_t curIdx = 0;

    foreach (rawLine; text.splitLines)
    {
        auto line = rawLine.strip;
        if (!line.length || (line.length >= 2 && line[0 .. 2] == "//"))
            continue;
        if (line == "}")
        {
            sec = Sec.root;
            continue;
        }
        if (line.startsWith("vcs {")) { sec = Sec.vcs; continue; }
        if (line.startsWith("dep-node ")) { sec = Sec.other; continue; }
        if (line.startsWith("zone "))
        {
            auto rest = line[5 .. $].strip;
            if (rest.length && rest[$ - 1] == '{')
                rest = rest[0 .. $ - 1].strip;
            StudioLoadZoneEntry z;
            z.zoneId = unquote(rest);
            z.label = z.zoneId;
            r.zones ~= z;
            curIdx = r.zones.length - 1;
            sec = Sec.zone;
            continue;
        }

        const sp = line.indexOf(' ');
        if (sp <= 0)
            continue;
        const key = line[0 .. sp].strip;
        const val = line[sp + 1 .. $].strip;

        final switch (sec)
        {
        case Sec.root:
            if (key == "app-name") r.appName = unquote(val);
            break;
        case Sec.vcs:
            if (key == "allowed") r.vcsAllowed = (val == "true" || val == "1");
            else if (key == "repo-url") r.repoUrl = unquote(val);
            else if (key == "issues-url") r.issuesUrl = unquote(val);
            break;
        case Sec.zone:
            if (curIdx >= r.zones.length)
                break;
            ref StudioLoadZoneEntry z = r.zones[curIdx];
            if (key == "label") z.label = unquote(val);
            else if (key == "subtree-hash") z.subtreeHash = unquote(val);
            else if (key == "last-invalidated-from") z.lastInvalidatedFrom = unquote(val);
            else if (key == "needs-remeasure") z.needsRemeasure = (val == "true" || val == "1");
            else if (key == "archived") z.archived = (val == "true" || val == "1");
            else if (key == "has-explicit-loader") z.hasExplicitLoader = (val == "true" || val == "1");
            else if (key == "sample-count") z.sampleCount = parseU(val);
            else if (key == "slow-count") z.slowCount = parseU(val);
            else if (key == "last-ms") z.lastMs = parseU(val);
            else if (key == "mean-ms") z.meanMs = parseU(val);
            else if (key == "median-ms") z.medianMs = parseU(val);
            else if (key == "mad-ms") z.madMs = parseU(val);
            else if (key == "p95-ms") z.p95Ms = parseU(val);
            else if (key == "max-ms") z.maxMs = parseU(val);
            else if (key == "last-anomaly") z.lastAnomaly = unquote(val);
            else if (key == "last-steps") z.lastSteps = splitQuotedList(val);
            break;
        case Sec.other:
            break;
        }
    }
    return r;
}

/// Discover and load `.dui/load-metrics.kdl` (honoring `$DUI_LOAD_METRICS_PATH`).
StudioLoadMetricsReport loadStudioLoadMetricsReport(string startDir = ".") @trusted nothrow
{
    try
    {
        auto envPath = environment.get("DUI_LOAD_METRICS_PATH", "").strip;
        if (envPath.length && exists(envPath))
            return parseStudioLoadMetricsKdl(readText(envPath), envPath);

        string cur = buildNormalizedPath(startDir);
        foreach (_; 0 .. 6)
        {
            const cand = buildPath(cur, ".dui", "load-metrics.kdl");
            if (exists(cand))
                return parseStudioLoadMetricsKdl(readText(cand), cand);
            const parent = dirName(cur);
            if (!parent.length || parent == cur)
                break;
            cur = parent;
        }
    }
    catch (Exception)
    {
    }
    return StudioLoadMetricsReport.init;
}

/// Build the DUI Designer **Load Performance** view showing slow zones, invalidated
/// dependency-graph nodes, VCS repo link status, and a contextual loading preview.
Widget buildLoadPerfView(
    in StudioLoadMetricsReport report,
    void delegate() @safe onRefresh,
    void delegate(string url) @safe onOpenUrl,
    void delegate() @safe onBack
) @trusted
{
    const slowCnt = report.slowZoneCount();
    const invCnt = report.invalidatedZoneCount();

    Widget[] kids;
    kids ~= HStack(
        VStack(
            Label("Load Performance Advisories", LabelStyle.title2).margin(0),
            Label(report.found
                ? ("Source: " ~ report.sourcePath)
                : "No .dui/load-metrics.kdl found yet. Run your DUI app or dui-load-analyze to populate runtime timings.",
                LabelStyle.secondary).wrap(true).width(Length.percent(100))
        ).spacing(2).flexGrow(1).minWidth(0),
        StyledButton("Refresh", ButtonVariant.bordered, onRefresh).anchorId("loadperf.refresh"),
        StyledButton("Back to Builder", ButtonVariant.plain, onBack).anchorId("loadperf.back")
    ).spacing(8).width(Length.percent(100)).alignItems(AlignItems.Center);

    kids ~= HStack(
        MetricStatCard("Tracked Zones", to!string(report.zones.length), "from load-metrics.kdl").flexGrow(1),
        MetricStatCard("Slow (Auto-Warn)", to!string(slowCnt), "p95 >= 1.0s, >= 3 runs").flexGrow(1),
        MetricStatCard("Invalidated", to!string(invCnt), "dependency changed").flexGrow(1)
    ).spacing(10).width(Length.percent(100)).alignItems(AlignItems.Stretch);

    if (report.found && report.repoUrl.length)
    {
        const target = report.issuesUrl.length ? report.issuesUrl : report.repoUrl;
        kids ~= Card(
            HStack(
                StatusIcon(UiStatus.info, 16f),
                VStack(
                    Label("Embedded VCS Report Link", LabelStyle.headline).margin(0),
                    Label(target, LabelStyle.caption).wrap(true).width(Length.percent(100))
                ).spacing(2).flexGrow(1).minWidth(0),
                Hyperlink("Open Issues", () @safe {
                    if (onOpenUrl !is null) onOpenUrl(target);
                }, LabelStyle.body, true)
            ).spacing(10).width(Length.percent(100)).alignItems(AlignItems.Center)
        );
    }
    else if (report.found && !report.vcsAllowed)
    {
        kids ~= Alert("VCS Metadata Disabled", "Repository URL embedding is disabled for this project.", AlertVariant.info);
    }

    if (!report.zones.length)
    {
        kids ~= Alert("No Recorded Slow Zones",
            "Annotate slow loaders with @dataZone / @loadStep (or run your app with LoadRegistry) and re-run dui-load-analyze.",
            AlertVariant.info);
    }
    else
    {
        Widget[] archivedCards;
        foreach (ref z; report.zones)
        {
            if (z.archived)
            {
                archivedCards ~= Card(
                    HStack(
                        Label(z.label.length ? z.label : z.zoneId, LabelStyle.headline).margin(0),
                        Badge("archived", BadgeVariant.outline),
                        z.subtreeHash.length
                            ? Badge(z.subtreeHash.length > 8 ? z.subtreeHash[0 .. 8] : z.subtreeHash, BadgeVariant.secondary)
                            : Container().width(0)
                    ).spacing(6).flexWrap(FlexWrap.Wrap).alignItems(AlignItems.Center),
                    Label("samples: " ~ to!string(z.sampleCount)
                        ~ " · p95: " ~ fmtMs(z.p95Ms)
                        ~ (z.medianMs > 0 ? (" · median: " ~ fmtMs(z.medianMs)) : ""),
                        LabelStyle.caption)
                );
                continue;
            }

            const bool isSlow = !z.needsRemeasure && z.sampleCount >= 3
                && (z.p95Ms >= 1000 || z.medianMs >= 1000);
            Widget[] tags = [
                Label(z.label.length ? z.label : z.zoneId, LabelStyle.headline).margin(0),
                Badge("id: " ~ z.zoneId, BadgeVariant.outline),
            ];
            if (z.needsRemeasure)
                tags ~= Badge("needs remeasure", BadgeVariant.secondary);
            else if (z.lastAnomaly == "statistical-spike")
                tags ~= Badge("statistical spike", BadgeVariant.destructive);
            else if (z.lastAnomaly == "ui-hang")
                tags ~= Badge("ui hang", BadgeVariant.destructive);
            else if (z.lastAnomaly == "crash-while-loading")
                tags ~= Badge("crash while loading", BadgeVariant.destructive);
            else if (isSlow && !z.hasExplicitLoader)
                tags ~= Badge("chronic slow (auto-warn)", BadgeVariant.destructive);
            else if (isSlow)
                tags ~= Badge("slow (explicit loader)", BadgeVariant.accent);
            else
                tags ~= Badge("healthy", BadgeVariant.secondary);

            string statsTxt = "samples: " ~ to!string(z.sampleCount)
                ~ " · p95: " ~ fmtMs(z.p95Ms);
            if (z.medianMs > 0)
                statsTxt ~= " · median: " ~ fmtMs(z.medianMs);
            if (z.madMs > 0)
                statsTxt ~= " · MAD: " ~ fmtMs(z.madMs);
            statsTxt ~= " · mean: " ~ fmtMs(z.meanMs) ~ " · max: " ~ fmtMs(z.maxMs);

            Widget[] cardKids = [
                HStack(tags).spacing(6).flexWrap(FlexWrap.Wrap).alignItems(AlignItems.Center),
                Label(statsTxt, LabelStyle.secondary),
            ];
            if (z.needsRemeasure && z.lastInvalidatedFrom.length)
                cardKids ~= Label("Reset reason: " ~ z.lastInvalidatedFrom, LabelStyle.caption).wrap(true);
            if (z.lastSteps.length)
            {
                string stepSummary;
                foreach (i, s; z.lastSteps)
                {
                    if (i > 0) stepSummary ~= "  ›  ";
                    stepSummary ~= s;
                }
                cardKids ~= hintSurface(
                    Label(stepSummary, LabelStyle.caption).wrap(true).paddingXY(8, 5).width(Length.percent(100)),
                    SurfaceRole.muted, false, 6f
                );
            }
            kids ~= Card(cardKids);
        }

        if (archivedCards.length)
        {
            kids ~= Separator(false);
            kids ~= Label("Previous build generations (immutable)", LabelStyle.title3).margin(0);
            foreach (ac; archivedCards)
                kids ~= ac;
        }
    }

    return ScrollView(
        VStack(kids).spacing(12).padding(18).width(Length.percent(100)).alignItems(AlignItems.Stretch)
    ).width(Length.percent(100)).flexGrow(1).clipContent(true);
}

unittest
{
    enum sample = `
app-name "sec-ui"
vcs {
    allowed true
    repo-url "https://github.com/acme/sec-ui"
    issues-url "https://github.com/acme/sec-ui/issues"
}
zone "protection-history" {
    label "Protection History"
    archived true
    subtree-hash "deadbeef12345678"
    needs-remeasure false
    has-explicit-loader false
    sample-count 4
    p95-ms 7100
    median-ms 7000
    mean-ms 6950
    max-ms 7200
    last-steps "Connecting","Querying history"
}
zone "feed" {
    label "Threat Feed"
    archived false
    needs-remeasure false
    has-explicit-loader false
    sample-count 6
    p95-ms 850
    median-ms 40
    mad-ms 2
    mean-ms 175
    max-ms 850
    last-anomaly "statistical-spike"
}
zone "settings" {
    label "Settings"
    archived false
    needs-remeasure true
    last-invalidated-from "descendant changed: fn.loadTheme"
    sample-count 0
}
`;
    const rep = parseStudioLoadMetricsKdl(sample, ".dui/load-metrics.kdl");
    assert(rep.found && rep.zones.length == 3);
    assert(rep.slowZoneCount() == 0);
    assert(rep.archivedZoneCount() == 1);
    assert(rep.invalidatedZoneCount() == 1);
    assert(rep.issuesUrl == "https://github.com/acme/sec-ui/issues");

    DuiApp app;
    app.init((ref UiBuilder ui) => buildLoadPerfView(rep, null, null, null),
        new SoftwareBackend(760, 600));
    app.dew.resize(760, 600);
    app.frame();
    bool sawTitle, sawSpike, sawArchived, sawReset;
    foreach (ref n; app.dew.ui.store.nodes)
    {
        if (n.text == "Load Performance Advisories") sawTitle = true;
        if (n.text == "statistical spike") sawSpike = true;
        if (n.text == "Previous build generations (immutable)") sawArchived = true;
        if (n.text == "Reset reason: descendant changed: fn.loadTheme") sawReset = true;
    }
    assert(sawTitle && sawSpike && sawArchived && sawReset);
}
