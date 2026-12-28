// Vulcão — desktop shell (Windows, macOS, Linux).
//
// One window, no browser chrome: the observatory site fills it. The window is
// created here with an external URL instead of a bundled page, so the app always
// shows the live site and there is nothing to rebuild when the site changes.

use tauri::{WebviewUrl, WebviewWindowBuilder};

const HOME: &str = "https://vulcao.org/";

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .setup(|app| {
            let url: tauri::Url = HOME.parse()?;
            WebviewWindowBuilder::new(app, "main", WebviewUrl::External(url))
                .title("Vulcão")
                .inner_size(1280.0, 860.0)
                .min_inner_size(900.0, 600.0)
                .theme(Some(tauri::Theme::Dark))
                .build()?;
            Ok(())
        })
        .run(tauri::generate_context!())
        .expect("erro ao iniciar o aplicativo");
}
