//! 路由装配。
//!
//! 所有业务端点都在 `/api/v1` 下；CORS 采用宽松策略（`allow_origin(Any)`），
//! 因为这是单用户、无鉴权的本地/局域网服务，Web 客户端需要跨域访问。

pub mod downloads;
pub mod events;
pub mod health;
pub mod plugins;
pub mod runtime;
pub mod userdata;

use axum::Router;
use axum::routing::{delete, get, patch, post};
use serde_json::json;
use tower_http::cors::{Any, CorsLayer};
use tower_http::trace::TraceLayer;

use crate::state::AppState;

/// 构造完整路由。
pub fn router(state: AppState) -> Router {
    let api = Router::new()
        .route("/api/v1/health", get(health::health))
        // 插件与在线代理
        .route("/api/v1/plugins", get(plugins::list))
        .route("/api/v1/plugins/install", post(plugins::install))
        .route(
            "/api/v1/plugins/{uuid}",
            patch(plugins::patch).delete(plugins::delete),
        )
        .route(
            "/api/v1/plugins/{uuid}/config",
            get(plugins::get_config).put(plugins::put_config),
        )
        .route("/api/v1/plugins/{uuid}/call", post(plugins::call))
        .route(
            "/api/v1/plugins/{uuid}/image",
            get(plugins::image_get).post(plugins::image_post),
        )
        // 运行时网络配置
        .route(
            "/api/v1/runtime/network",
            get(runtime::get_network).put(runtime::put_network),
        )
        // 下载库
        .route("/api/v1/downloads/comics", get(downloads::list_comics))
        .route(
            "/api/v1/downloads/comics/{source}/{comic_id}",
            get(downloads::get_comic).delete(downloads::delete_comic),
        )
        .route(
            "/api/v1/downloads/comics/{source}/{comic_id}/chapters/{chapter_key}",
            get(downloads::get_chapter).delete(downloads::delete_chapter),
        )
        .route(
            "/api/v1/downloads/comics/{source}/{comic_id}/export",
            get(downloads::export_comic),
        )
        .route("/api/v1/downloads/assets", get(downloads::asset))
        // 下载队列
        .route(
            "/api/v1/downloads/tasks",
            get(downloads::list_tasks).post(downloads::create_task),
        )
        .route(
            "/api/v1/downloads/tasks/{task_key}",
            delete(downloads::delete_task),
        )
        .route(
            "/api/v1/downloads/tasks/{task_key}/cancel",
            post(downloads::cancel_task),
        )
        .route(
            "/api/v1/downloads/tasks/{task_key}/retry",
            post(downloads::retry_task),
        )
        // 实时事件（WebSocket 订阅）
        .route("/api/v1/ws", get(events::ws))
        // 用户数据：静态路由优先于 `{collection}`，不会互相抢
        .route("/api/v1/collections", get(collections))
        .route("/api/v1/{collection}", get(userdata::list))
        .route(
            "/api/v1/{collection}/{key}",
            get(userdata::get)
                .put(userdata::upsert)
                .delete(userdata::delete),
        );

    api.with_state(state)
        .layer(cors())
        .layer(TraceLayer::new_for_http())
}

/// 表清单（便于 Web 客户端自省）。
async fn collections() -> axum::Json<serde_json::Value> {
    axum::Json(json!({ "collections": userdata::collections() }))
}

fn cors() -> CorsLayer {
    CorsLayer::new()
        .allow_origin(Any)
        .allow_methods(Any)
        .allow_headers(Any)
}
