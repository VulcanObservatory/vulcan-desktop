// Vulcão — desktop shell (Windows, macOS, Linux).
//
// One window, no browser chrome: the observatory site fills it. The window is
// created here with an external URL instead of a bundled page, so the app always
// shows the live site and there is nothing to rebuild when the site changes.

use std::path::{Path, PathBuf};
use tauri::{Manager, WebviewUrl, WebviewWindowBuilder};

const HOME: &str = "https://vulcao.org/";

/// Routes the CI smoke test walks through, in order, when VULCAN_SMOKE_OUT is set.
const SMOKE_ROUTES: [&str; 6] = ["/", "/mapa/", "/jornal/", "/pessoas/", "/videos/", "/biblioteca/"];

/// WebKitGTK renders through DMABUF since 2.42. On several Linux setups that
/// path paints nothing at all (NVIDIA drivers, some AMD/Intel + Wayland
/// sessions, VMs and remote desktops), which is exactly the blank window people
/// report. Asking for WebKit's shared-memory renderer up front costs nothing on
/// a healthy machine and fixes the blank one. VULCAN_DMABUF=1 keeps the default
/// for anyone who knows their GPU handles it.
fn force_safe_renderer() {
    if std::env::var_os("WEBKIT_DISABLE_DMABUF_RENDERER").is_some() {
        return;
    }
    if std::env::var("VULCAN_DMABUF").ok().as_deref() == Some("1") {
        return;
    }
    std::env::set_var("WEBKIT_DISABLE_DMABUF_RENDERER", "1");
}

/// WebKitGTK plays media through GStreamer. When a page creates an audio or
/// video element and the GStreamer plugin that provides the sink is missing,
/// WebKit's web process aborts (the window goes white and stays white). The
/// plugins ship inside this bundle (bundle.resources → gst-plugins); the system
/// directories stay in the path as a fallback for machines that have them.
fn point_gstreamer_at_bundled_plugins(app: &tauri::App) {
    let mut dirs: Vec<PathBuf> = Vec::new();

    if let Ok(resources) = app.path().resource_dir() {
        let bundled = resources.join("gst-plugins");
        if bundled.is_dir() {
            dirs.push(bundled);
        }
    }
    for system in [
        "/usr/lib/x86_64-linux-gnu/gstreamer-1.0",
        "/usr/lib/aarch64-linux-gnu/gstreamer-1.0",
        "/usr/lib64/gstreamer-1.0",
        "/usr/lib/gstreamer-1.0",
    ] {
        let path = Path::new(system);
        if path.is_dir() {
            dirs.push(path.to_path_buf());
        }
    }
    if dirs.is_empty() {
        return;
    }

    // Keep whatever the user already configured, then add ours.
    if let Some(existing) = std::env::var_os("GST_PLUGIN_PATH") {
        let mut all: Vec<PathBuf> = std::env::split_paths(&existing).collect();
        all.extend(dirs.iter().cloned());
        dirs = all;
    }
    if let Ok(joined) = std::env::join_paths(&dirs) {
        std::env::set_var("GST_PLUGIN_PATH", joined);
    }

    // A registry built without a scanner can miss plugins; use the bundled one.
    if std::env::var_os("GST_PLUGIN_SCANNER").is_none() {
        if let Ok(resources) = app.path().resource_dir() {
            let scanner = resources.join("gst-plugins").join("gst-plugin-scanner");
            if scanner.is_file() {
                std::env::set_var("GST_PLUGIN_SCANNER", scanner);
            }
        }
    }
}

/// CI-only: walk the main screens and write one line per step to the file named
/// by VULCAN_SMOKE_OUT, so the runner can screenshot each screen. Does nothing
/// in a normal run.
fn run_smoke_walk(app: &tauri::AppHandle) {
    let Ok(out) = std::env::var("VULCAN_SMOKE_OUT") else {
        return;
    };
    let Some(window) = app.get_webview_window("main") else {
        return;
    };
    std::thread::spawn(move || {
        let write = |line: &str| {
            use std::io::Write;
            if let Some(dir) = std::path::Path::new(&out).parent() {
                let _ = std::fs::create_dir_all(dir);
            }
            match std::fs::OpenOptions::new().create(true).append(true).open(&out) {
                Ok(mut file) => {
                    let _ = writeln!(file, "{line}");
                }
                // A smoke run that cannot write is a failed smoke run: say why
                // instead of staying quiet.
                Err(err) => eprintln!("smoke: nao consegui escrever em {out}: {err}"),
            }
        };
        // The first navigation is the window's own; give the site time to boot.
        std::thread::sleep(std::time::Duration::from_secs(12));
        for route in SMOKE_ROUTES {
            let url = if route == "/" { HOME.to_string() } else { format!("https://vulcao.org{route}") };
            if let Ok(parsed) = url.parse() {
                let _ = window.navigate(parsed);
            }
            // Announce the screen only after it had time to load and paint, so a
            // line always means "this route is on screen now" and the runner's
            // screenshot can never drift onto the next one.
            std::thread::sleep(std::time::Duration::from_secs(9));
            write(&format!("step {route}"));
            std::thread::sleep(std::time::Duration::from_secs(2));
        }
        write("done");
    });
}

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    force_safe_renderer();

    tauri::Builder::default()
        .setup(|app| {
            point_gstreamer_at_bundled_plugins(app);

            let url: tauri::Url = HOME.parse()?;
            WebviewWindowBuilder::new(app, "main", WebviewUrl::External(url))
                .title("Vulcão")
                .inner_size(1280.0, 860.0)
                .min_inner_size(900.0, 600.0)
                .theme(Some(tauri::Theme::Dark))
                .build()?;

            run_smoke_walk(app.handle());
            Ok(())
        })
        .run(tauri::generate_context!())
        .expect("erro ao iniciar o aplicativo");
}
