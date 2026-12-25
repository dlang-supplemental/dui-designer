/// Structured in-app changelog highlights for DUI Designer ("What's new").
module dui_designer.changelog_data;

import dui_designer.designer_splash : designerVersion;

struct ChangelogHighlight
{
    string icon;
    string title;
    string body;
    string settingTarget;
    string actionLabel;
}

struct ChangelogRelease
{
    string version_;
    string summary;
    string fullNotesHost;
    string fullNotesUrl;
    immutable(ChangelogHighlight)[] items;
}

static immutable ChangelogRelease[] designerChangelogReleases = [
    ChangelogRelease(
        "0.1.0",
        "First standalone release of DUI Designer — Craft-style visual UI builder with live Protobuf/gRPC RPC, artistic launch splash preview, and bundled DUI Demo with local version switching.",
        "GitHub",
        "https://github.com/dlang-supplemental/dui-designer/releases/tag/v0.1.0",
        [
            ChangelogHighlight(
                "sparkles",
                "Standalone studio + bundled DUI Demo",
                "Open DUI Demo right from the top bar, switch between locally installed or DUB-cached Demo versions offline, and jump straight from any selected widget in the Inspector to its live Demo section.",
                "settings.rendering",
                "Open this setting"
            ),
            ChangelogHighlight(
                "terminal",
                "Live Protobuf/gRPC editor RPC",
                "Agents and CLI tools inspect and mutate the live canvas tree in-memory over pipe://dui-designer, unix://, grpc://, or mem:// via `dui-designer rpc`.",
            ),
            ChangelogHighlight(
                "layers",
                "Project-pinned DUI version detection",
                "Opening a design inside a DUB project automatically detects the pinned `dui` version from `dub.selections.json` or `dub.sdl` and selects the matching local `dui-demo` build.",
            ),
        ]
    ),
];

string activeChangelogVersion() @safe pure nothrow
{
    return designerVersion;
}
