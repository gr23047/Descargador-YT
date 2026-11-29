use serde::Deserialize;
use serde_json::{Value, json};
use std::os::unix::process::CommandExt;
use std::{
    collections::{HashMap, HashSet, VecDeque},
    io::{self, BufRead, BufReader, Write},
    path::PathBuf,
    process::{Command, Stdio},
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
        mpsc,
    },
    thread,
    time::Duration,
};

#[derive(Debug, Deserialize, Clone)]
#[serde(deny_unknown_fields)]
struct Download {
    id: String,
    url: String,
    folder: String,
    mode: String,
    format: String,
    quality: String,
    playlist: bool,
    skip_existing: bool,
    fragments: u8,
}

#[derive(Deserialize)]
#[serde(tag = "command", rename_all = "snake_case")]
enum Request {
    Download {
        #[serde(flatten)]
        job: Download,
    },
    Cancel {
        id: String,
    },
    Shutdown,
}

fn emit(value: Value) {
    let mut out = io::stdout().lock();
    let _ = writeln!(out, "{value}");
}
fn status(id: &str, state: &str, message: &str) {
    emit(json!({"event":"status", "id":id, "state":state, "message":message}));
}
fn validate(job: &mut Download) -> Result<(), String> {
    if job.id.is_empty() || job.id.len() > 100 {
        return Err("Identificador inválido".into());
    }
    let url = url::Url::parse(&job.url).map_err(|_| "Enlace inválido")?;
    let host = url.host_str().unwrap_or_default();
    if !matches!(url.scheme(), "http" | "https")
        || !(host == "youtube.com" || host.ends_with(".youtube.com") || host == "youtu.be")
        || !url.username().is_empty()
        || url.password().is_some()
        || url.port().is_some()
    {
        return Err("Introduce un enlace de YouTube o youtu.be".into());
    }
    if !job.playlist && url.path().trim_end_matches('/') == "/playlist" {
        return Err("Para descargar un solo video, pega el enlace de ese video".into());
    }
    let valid = match job.mode.as_str() {
        "audio" => {
            ["mp3", "m4a", "opus", "flac"].contains(&job.format.as_str())
                && ["128K", "192K", "256K", "320K", "0"].contains(&job.quality.as_str())
        }
        "video" => {
            ["mp4", "mkv"].contains(&job.format.as_str())
                && ["480", "720", "1080", "1440", "2160", "best"].contains(&job.quality.as_str())
        }
        _ => false,
    };
    if !valid || !(1..=8).contains(&job.fragments) {
        return Err("Formato, calidad o paralelismo inválido".into());
    }
    if job.folder.trim().is_empty() {
        return Err("Elige una carpeta de destino".into());
    }
    let folder = if job.folder == "~" || job.folder.starts_with("~/") {
        PathBuf::from(std::env::var("HOME").map_err(|_| "HOME no está definido")?)
            .join(job.folder.strip_prefix("~/").unwrap_or(""))
    } else {
        PathBuf::from(&job.folder)
    };
    if !folder.is_absolute() {
        return Err("La carpeta debe ser una ruta absoluta".into());
    }
    std::fs::create_dir_all(&folder).map_err(|e| format!("No se puede crear la carpeta: {e}"))?;
    job.folder = folder
        .canonicalize()
        .map_err(|e| e.to_string())?
        .to_string_lossy()
        .into_owned();
    Ok(())
}
fn arguments(job: &Download) -> Vec<String> {
    let mut args: Vec<String> = [
        "--ignore-config",
        "--newline",
        "--no-colors",
        "--no-simulate",
        "--progress",
        "--progress-delta",
        "0.25",
        "--continue",
        "--no-overwrites",
        "--embed-metadata",
        "--socket-timeout",
        "20",
        "--retries",
        "5",
        "--fragment-retries",
        "5",
        "--progress-template",
        "download:PROGRESS:%(progress._percent_str)s|%(progress._speed_str)s|%(progress._eta_str)s",
        "--print",
        "before_dl:TRACK:%(playlist_index|1)s/%(n_entries|?)s - %(title)s",
        "--print",
        "after_move:SAVED:%(filepath)s",
    ]
    .iter()
    .map(|s| s.to_string())
    .collect();
    args.push(
        if job.playlist {
            "--yes-playlist"
        } else {
            "--no-playlist"
        }
        .into(),
    );
    let profile = format!("{}-{}-{}", job.mode, job.format, job.quality);
    args.extend(["--concurrent-fragments".into(), job.fragments.to_string(), "-P".into(), job.folder.clone(), "-o".into(),
        format!("{profile}/%(playlist_title|Singles)s/%(playlist_index|0)03d - %(title).150B [%(id)s].%(ext)s")]);
    if job.mode == "audio" {
        args.extend(
            [
                "-f",
                "bestaudio/best",
                "-x",
                "--audio-format",
                &job.format,
                "--audio-quality",
                &job.quality,
            ]
            .map(String::from),
        );
    } else {
        let filter = if job.quality == "best" {
            String::new()
        } else {
            format!("[height<= {}]", job.quality).replace(' ', "")
        };
        let selection = if job.format == "mp4" {
            format!("bv*{filter}[ext=mp4]+ba[ext=m4a]/b{filter}[ext=mp4]/bv*{filter}+ba/b{filter}")
        } else {
            format!("bv*{filter}+ba/b{filter}")
        };
        args.extend([
            "-f".into(),
            selection,
            "--merge-output-format".into(),
            job.format.clone(),
            "--remux-video".into(),
            job.format.clone(),
        ]);
    }
    if job.skip_existing {
        args.extend([
            "--download-archive".into(),
            PathBuf::from(&job.folder)
                .join(format!(".moonmusic-{profile}.txt"))
                .to_string_lossy()
                .into_owned(),
        ]);
    }
    args.extend(["--".into(), job.url.clone()]);
    args
}
fn output_line(id: &str, line: &str) {
    if let Some(data) = line.strip_prefix("PROGRESS:") {
        let fields: Vec<_> = data.split('|').collect();
        let percent = fields[0]
            .trim()
            .trim_end_matches('%')
            .parse::<f64>()
            .ok()
            .filter(|p| p.is_finite())
            .map(|p| p.clamp(0.0, 100.0));
        emit(
            json!({"event":"progress", "id":id, "percent":percent, "speed":fields.get(1).unwrap_or(&"").trim(), "eta":fields.get(2).unwrap_or(&"").trim()}),
        );
    } else if let Some(title) = line.strip_prefix("TRACK:") {
        emit(json!({"event":"track", "id":id, "title":title}));
    } else if let Some(path) = line.strip_prefix("SAVED:") {
        emit(json!({"event":"saved", "id":id, "path":path}));
    } else {
        emit(json!({"event":"log", "id":id, "message":line}));
    }
}
fn run(job: Download, cancel: Arc<AtomicBool>) {
    if cancel.load(Ordering::SeqCst) {
        status(&job.id, "cancelled", "Cancelado");
        return;
    }
    let mut command = Command::new("yt-dlp");
    command
        .args(arguments(&job))
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .process_group(0);
    let mut child = match command.spawn() {
        Ok(child) => child,
        Err(e) => {
            status(
                &job.id,
                "failed",
                &format!("No se pudo iniciar yt-dlp: {e}"),
            );
            return;
        }
    };
    status(&job.id, "running", "Descargando…");
    let stdout = child.stdout.take().unwrap();
    let stderr = child.stderr.take().unwrap();
    let id = job.id.clone();
    let out = thread::spawn(move || {
        for line in BufReader::new(stdout).lines().map_while(Result::ok) {
            output_line(&id, &line);
        }
    });
    let id = job.id.clone();
    let err = thread::spawn(move || {
        for line in BufReader::new(stderr).lines().map_while(Result::ok) {
            emit(json!({"event":"log", "id":id, "message":line}));
        }
    });
    let (state, message) = loop {
        if cancel.load(Ordering::SeqCst) {
            // Kill the process group, including any FFmpeg child, before reaping its leader.
            unsafe {
                libc::kill(-(child.id() as i32), libc::SIGKILL);
            }
            let _ = child.wait();
            break (
                "cancelled",
                "Cancelado; los fragmentos permiten reanudar".to_string(),
            );
        }
        match child.try_wait() {
            Ok(Some(exit)) => {
                break if exit.success() {
                    ("completed", "Descarga terminada".into())
                } else {
                    (
                        "failed",
                        format!("yt-dlp terminó con {exit}. Revisa el registro."),
                    )
                };
            }
            Ok(None) => thread::sleep(Duration::from_millis(100)),
            Err(e) => {
                unsafe {
                    libc::kill(-(child.id() as i32), libc::SIGKILL);
                }
                let _ = child.wait();
                break ("failed", e.to_string());
            }
        }
    };
    let _ = out.join();
    let _ = err.join();
    status(&job.id, state, &message);
}
fn main() {
    let dependencies: Vec<_> = ["yt-dlp", "ffmpeg", "ffprobe"]
        .into_iter()
        .map(|name| {
            let present = Command::new(name)
                .arg(if name == "yt-dlp" {
                    "--version"
                } else {
                    "-version"
                })
                .stdin(Stdio::null())
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .status()
                .is_ok_and(|s| s.success());
            json!({"name":name,"available":present})
        })
        .collect();
    let ready = dependencies.iter().all(|d| d["available"] == true);
    emit(
        json!({"event":"ready", "dependencies":dependencies, "available":ready, "max_parallel":2}),
    );
    let (tx, rx) = mpsc::channel();
    thread::spawn(move || {
        for line in io::stdin().lock().lines() {
            match line {
                Ok(line) => {
                    if tx.send(line).is_err() {
                        return;
                    }
                }
                Err(_) => break,
            }
        }
    });
    let (done_tx, done_rx) = mpsc::channel();
    let mut pending: VecDeque<Download> = VecDeque::new();
    let mut active: HashMap<String, (Arc<AtomicBool>, String)> = HashMap::new();
    let mut seen = HashSet::new();
    let mut shutdown = false;
    loop {
        while let Ok(id) = done_rx.try_recv() {
            active.remove(&id);
        }
        if !shutdown {
            match rx.recv_timeout(Duration::from_millis(50)) {
                Ok(line) => match serde_json::from_str::<Request>(&line) {
                    Ok(Request::Download { mut job }) => {
                        let error = if !ready {
                            Some("Faltan yt-dlp, FFmpeg o ffprobe".into())
                        } else if seen.contains(&job.id) {
                            Some("Identificador repetido".into())
                        } else if pending.len() >= 100 {
                            Some("La cola está llena (100 trabajos)".into())
                        } else {
                            validate(&mut job).err()
                        };
                        if let Some(message) = error {
                            emit(json!({"event":"error", "id":job.id, "message":message}));
                        } else {
                            seen.insert(job.id.clone());
                            status(&job.id, "queued", "En cola");
                            pending.push_back(job);
                        }
                    }
                    Ok(Request::Cancel { id }) => {
                        if let Some(index) = pending.iter().position(|j| j.id == id) {
                            pending.remove(index);
                            status(&id, "cancelled", "Cancelado antes de iniciar");
                        } else if let Some((flag, _)) = active.get(&id) {
                            flag.store(true, Ordering::SeqCst);
                        }
                    }
                    Ok(Request::Shutdown) => shutdown = true,
                    Err(e) => {
                        emit(json!({"event":"error", "message":format!("Comando inválido: {e}")}))
                    }
                },
                Err(mpsc::RecvTimeoutError::Disconnected) => shutdown = true,
                Err(mpsc::RecvTimeoutError::Timeout) => {}
            }
        }
        if shutdown {
            for job in pending.drain(..) {
                status(&job.id, "cancelled", "Aplicación cerrada");
            }
            for (flag, _) in active.values() {
                flag.store(true, Ordering::SeqCst);
            }
            if active.is_empty() {
                break;
            }
            thread::sleep(Duration::from_millis(50));
        } else {
            while active.len() < 2 {
                // Serialize jobs targeting the same directory to avoid archive/file races.
                let Some(index) = pending
                    .iter()
                    .position(|job| !active.values().any(|(_, folder)| folder == &job.folder))
                else {
                    break;
                };
                let job = pending.remove(index).unwrap();
                let flag = Arc::new(AtomicBool::new(false));
                active.insert(job.id.clone(), (flag.clone(), job.folder.clone()));
                let done = done_tx.clone();
                thread::spawn(move || {
                    let id = job.id.clone();
                    run(job, flag);
                    let _ = done.send(id);
                });
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn job() -> Download {
        Download {
            id: "test".into(),
            url: "https://youtube.com/watch?v=abc&list=xyz".into(),
            folder: std::env::temp_dir().to_string_lossy().into_owned(),
            mode: "audio".into(),
            format: "mp3".into(),
            quality: "192K".into(),
            playlist: false,
            skip_existing: true,
            fragments: 4,
        }
    }
    #[test]
    fn rejects_host_spoofing_and_options() {
        for url in [
            "file:///etc/passwd",
            "https://youtube.com.evil.org/a",
            "https://youtube.com@evil.org/a",
            "--exec=oops",
        ] {
            let mut j = job();
            j.url = url.into();
            assert!(validate(&mut j).is_err());
        }
        let mut j = job();
        j.format = "--exec".into();
        assert!(validate(&mut j).is_err());
    }
    #[test]
    fn single_and_playlist_are_explicit() {
        let mut j = job();
        assert!(validate(&mut j).is_ok());
        let args = arguments(&j);
        assert!(args.contains(&"--no-playlist".into()));
        assert_eq!(args[args.len() - 2], "--");
        j.playlist = true;
        assert!(arguments(&j).contains(&"--yes-playlist".into()));
        j.url = "https://www.youtube.com/playlist?list=xyz".into();
        assert!(validate(&mut j).is_ok());
        j.playlist = false;
        assert!(validate(&mut j).is_err());
    }
    #[test]
    fn video_limits_and_archives_are_separate() {
        let mut j = job();
        let audio = arguments(&j);
        j.mode = "video".into();
        j.format = "mp4".into();
        j.quality = "1080".into();
        assert!(validate(&mut j).is_ok());
        let video = arguments(&j);
        assert!(video.iter().any(|a| a.contains("[height<=1080]")));
        assert!(!video.contains(&"-x".into()));
        let archive = |args: Vec<String>| {
            args[args.iter().position(|a| a == "--download-archive").unwrap() + 1].clone()
        };
        assert_ne!(archive(audio), archive(video));
    }
}
