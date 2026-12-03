<script setup>
import { withBase } from 'vitepress'
</script>

# Your first plugin

The starter repo contains a source script and offline parser tests for a fictional site at `example.org`. Copy it, run the tests, then replace the URL and selectors with those for your site.

If Rhai is new to you, read [what it is and why Aikatsu uses it](./index.md#what-is-rhai) first.

## Before you start

Each [Aikatsu release](https://github.com/KidiXDev/aikatsu/releases/latest) includes a prebuilt `aikatsu-plugin` for Linux (x86-64), Windows (x64) and macOS (Apple Silicon). Extract the `aikatsu-plugin-…` archive for your system and put the binary on PATH. You can skip the build steps below and run `aikatsu-plugin` wherever they use `cargo run -p aikatsu-core --bin aikatsu-plugin --`. You still need the Aikatsu source for the starter repo.

To build the CLI yourself, install these tools:

- A current stable [Rust toolchain through rustup](https://www.rust-lang.org/tools/install), including `rustc` and `cargo`.
- On Linux, a C/C++ compiler and linker, CMake, pkg-config, and Clang with its libclang development library. These build the core's native dependencies even though the CLI has no graphical interface.
- On Windows, the MSVC Rust toolchain, Visual Studio Build Tools with the C++ workload and Windows SDK, CMake, NASM, and LLVM with libclang. Build from a Visual Studio developer command prompt so the compiler and linker are on PATH.
- Git to clone the [Aikatsu repository](https://github.com/KidiXDev/aikatsu), or download and extract its source archive.

Keep the full checkout, including `Cargo.lock` and `.cargo/config.toml`, and run the commands below from its root. Cargo downloads the Rust dependencies, including Rhai, on the first build. That build needs internet access, even though the starter tests run offline afterward.

The HTTP client's native TLS dependency uses libclang to generate Rust bindings. If the build reports that it can't find libclang, set `LIBCLANG_PATH` to the folder containing `libclang.so` on Linux or `libclang.dll` on Windows.

You don't need Qt, Flutter, Node.js, a separate Rhai installation, or an app signing key for this tutorial. The files you'll edit are `index.json`, the source script, and its test script, all included in the starter below.

## Build the CLI

From an Aikatsu checkout:

```sh
cargo build -p aikatsu-core --bin aikatsu-plugin
```

The binary is `target/debug/aikatsu-plugin`, or `target/debug/aikatsu-plugin.exe` on Windows. This builds the core CLI without the Qt or Flutter interfaces. After building it once, you can run that binary directly while editing your scripts. Script changes don't require rebuilding the CLI.

Run the starter tests:

```sh
cargo run -p aikatsu-core --bin aikatsu-plugin -- test docs/public/examples/hello-source
```

The five included tests run without network requests and should all pass.

## Copy the starter

The files are included at `docs/public/examples/hello-source/` in this checkout. Copy that folder into your own repo, or download each file:

- <a :href="withBase('/examples/hello-source/index.json')" download>index.json</a>
- <a :href="withBase('/examples/hello-source/sources/example.rhai')" download>sources/example.rhai</a>
- <a :href="withBase('/examples/hello-source/tests/example.rhai')" download>tests/example.rhai</a>

Keep this layout so the CLI can find the tests:

```text
hello-source/
├── index.json
├── sources/
│   └── example.rhai
└── tests/
    └── example.rhai
```

## Source script

The app calls four entry points: `search`, `episodes`, `heights`, and `stream`. Separate parser functions accept HTML directly so they can be tested with saved pages.

<<< @/public/examples/hello-source/sources/example.rhai{rust}

The example expects search cards with `.anime-card`, episode links with `a.episode`, and direct video sources inside `<video>`. Real sites often use different markup, embeds, or JSON endpoints. Replace the selectors to match your site's pages.

## Adapt it to a real site

1. Change `BASE` to the site's actual URL.
2. Save small HTML examples from its search, series, and episode pages.
3. Update each parser to match those pages.
4. Return absolute URLs. A relative URL alone won't tell the player which host to use.
5. Resolve the real media URL in `stream`, not just the watch-page URL.
6. Keep the site's name in errors so people know which source failed.

`page` and `fetch` make HTTP requests. They don't run a site's JavaScript like a browser. If JavaScript builds the video URL, reproduce the requests or parsing needed to get it.

## Parser tests

<<< @/public/examples/hello-source/tests/example.rhai{rust}

The tests call `parse_search`, `parse_episodes`, and `parse_sources` with saved HTML, so you can test parser changes offline.

The app sorts returned episodes by number. Your parser can return them in any order, but each number must identify the correct episode.

## Refresh the index

After editing a script, run the CLI's `index` command against your repo folder. For the included example, from the Aikatsu root:

```sh
cargo run -p aikatsu-core --bin aikatsu-plugin -- index docs/public/examples/hello-source
```

Replace the final path with your repo's folder. The command compiles every listed script and recalculates its SHA-256. Update the plugin version separately.

Once your offline tests pass, try a [live check](./testing.md#try-the-real-site), then [publish the repo](./publishing.md).
