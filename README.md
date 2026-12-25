# DUI Designer

Craft-style visual UI designer for [DUI](https://github.com/dlang-supplemental/dui) with live Protobuf/gRPC editor RPC (`dui-designer rpc`), `.dui.kdl`/`.json`/`.d` export, artistic launch splash preview, and bundled **DUI Demo** (`dui-demo`).

## Combined Installer & Cross-Launch

Releases ship **DUI Designer** and **DUI Demo** together in a single installer:

- **Start Menu:** `DUI Designer` and `DUI Demo`
- **CLI Shims:** `dui-designer` and `dui-demo`
- **Cross-launch:** Open **DUI Demo** directly from Designer's top bar (with an offline local version switcher and project-pinned `dui` version detection), or click **View `<Widget>` in DUI Demo** inside the Inspector to deep-link to that widget's showcase section.
- **Docker / Read-only CI:** Version discovery honors `$DUI_DEMO_REGISTRY_DIR` and `$DUI_DEMO_PATHS`, filters manifests by `<os>-<arch>`, skips stale entries, and never writes when `DUI_NO_REGISTER=1` or `CI=true`.

## Build & Run

```powershell
dub test --compiler=ldc2
dub build --compiler=ldc2 --config=windowed --build=release
.\dui-designer.exe --self-test
```

## License

Boost Software License 1.0 (`LICENSE`). Bundled Google Sans font is licensed under SIL OFL 1.1 (`OFL.txt`).
