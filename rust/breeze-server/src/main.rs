//! `breeze-server` 二进制入口。

use anyhow::Result;
use breeze_server::config::{Config, ParsedArgs, USAGE};
use breeze_server::{AppState, app};
use tracing_subscriber::EnvFilter;

#[tokio::main]
async fn main() -> Result<()> {
    init_tracing();

    let ParsedArgs::Run(config) = Config::parse_args(std::env::args().skip(1))? else {
        print!("{USAGE}");
        return Ok(());
    };

    tracing::info!(
        "starting breeze-server data_dir={} host={} port={}",
        config.data_dir.display(),
        config.host,
        config.port
    );

    let address = config.socket_addr()?;
    let state = AppState::new(config)?;
    let router = app(state);

    let listener = tokio::net::TcpListener::bind(address).await?;
    tracing::info!("listening on http://{address}");

    axum::serve(listener, router)
        .with_graceful_shutdown(shutdown_signal())
        .await?;
    Ok(())
}

fn init_tracing() {
    let filter = EnvFilter::try_from_default_env()
        .unwrap_or_else(|_| EnvFilter::new("info,breeze_server=info,breeze_core=info"));
    let _ = tracing_subscriber::fmt()
        .with_env_filter(filter)
        .with_target(true)
        .try_init();
}

async fn shutdown_signal() {
    let _ = tokio::signal::ctrl_c().await;
    tracing::info!("shutdown signal received");
}
