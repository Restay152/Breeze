//! 本地存储层。
//!
//! - [`schema`]：建表 / 迁移（v3，与 Dart 侧 `lib/database/` 一致）。
//! - [`sql`]：应用运行期的 SQLite 连接、参数化执行、事务与表变更观察者。
//! - [`plugin_config`]：插件配置的读-改-写语义。
//! - [`obx_reader`]：不依赖 libobjectbox，直接从 LMDB 读取旧 ObjectBox 数据。
//! - [`obx_archive`]：迁移完成后压缩旧 `data.mdb`。

pub mod obx_archive;
pub mod obx_reader;
pub mod plugin_config;
pub mod schema;
pub mod sql;
