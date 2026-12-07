import 'package:bloc/bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:zephyr/main.dart';
import 'package:zephyr/model/comic_info_meta.dart';
import 'package:zephyr/object_box/model.dart';
import 'package:zephyr/page/comic_follow/cubit/search_subscription_detection.dart';
import 'package:zephyr/page/comic_follow/cubit/search_subscription_state.dart';
import 'package:zephyr/service/search_subscription/search_subscription_service.dart';
import 'package:zephyr/widgets/comic_entry/models/models.dart';

export 'package:zephyr/page/comic_follow/cubit/search_subscription_state.dart';

/// 搜索订阅：把一次搜索存成可重复巡检的条目。
///
/// 只拉第 1 页（已过屏蔽词）判断「第一本换人 / 章节数变多」，红点一直保留到
/// 用户进结果页看到第一页，或手动「全部标为已读」为止。
class SearchSubscriptionCubit extends Cubit<SearchSubscriptionState> {
  SearchSubscriptionCubit({
    SearchSubscriptionGateway? gateway,
    Future<void> Function(int updateCount)? notify,
    // 单测里关掉构造期自动加载，避免它与用例里显式的 loadFromDatabase 竞争。
    bool loadOnCreate = true,
  }) : _gateway = gateway ?? SearchSubscriptionService.gateway,
       _notify = notify ?? SearchSubscriptionService.instance.notifyUpdate,
       super(const SearchSubscriptionState()) {
    if (loadOnCreate) loadFromDatabase();
  }

  final SearchSubscriptionGateway _gateway;
  final Future<void> Function(int updateCount) _notify;

  /// 从数据库加载到全局内存状态。
  Future<void> loadFromDatabase() async {
    emit(state.copyWith(status: SearchSubscriptionStatus.loading));
    try {
      final items = await SearchSubscriptionService.instance.listActive();
      if (isClosed) return;
      emit(
        state.copyWith(
          status: SearchSubscriptionStatus.success,
          items: items,
          result: '',
          revision: state.revision + 1,
        ),
      );
    } catch (e, s) {
      logger.e('加载搜索订阅失败', error: e, stackTrace: s);
      if (isClosed) return;
      emit(
        state.copyWith(
          status: SearchSubscriptionStatus.failure,
          result: e.toString(),
        ),
      );
    }
  }

  void setFilter(SearchSubscriptionFilter filter) {
    if (isClosed) return;
    emit(state.copyWith(filter: filter));
  }

  void setSort(SearchSubscriptionSort sort) {
    if (isClosed) return;
    emit(state.copyWith(sort: sort));
  }

  /// 当前搜索是否已订阅（按干净输入算出的 [uniqueKey]）。
  bool isSubscribed(String uniqueKey) {
    final item = state.byKey(uniqueKey);
    return item != null && !item.deleted;
  }

  SearchSubscription? subscriptionFor(String uniqueKey) {
    final item = state.byKey(uniqueKey);
    if (item == null || item.deleted) return null;
    return item;
  }

  /// 新增或复活一条订阅：基线直接对齐「当前第一页第一本」，所以订阅当下没有红点。
  Future<SearchSubscription> addOrUpdate({
    required String source,
    required String keyword,
    required Map<String, dynamic> extern,
    required String firstComicId,
    required String firstComicTitle,
    ComicImage? cover,
    int chapterCount = 0,
  }) async {
    final now = DateTime.now().toUtc();
    final normalizedSource = source.trim();
    final normalizedKeyword = keyword.trim();
    final normalizedExtern = Map<String, dynamic>.from(extern);
    final uniqueKey = searchSubscriptionUniqueKey(
      normalizedSource,
      normalizedKeyword,
      normalizedExtern,
    );
    final existing = await SearchSubscriptionService.instance.getByKey(
      uniqueKey,
    );
    final count = chapterCount < 0 ? 0 : chapterCount;
    final entity = SearchSubscription(
      id: existing?.id ?? 0,
      uniqueKey: uniqueKey,
      source: normalizedSource,
      keyword: normalizedKeyword,
      extern: normalizedExtern,
      lastFirstComicId: firstComicId.trim(),
      lastFirstComicTitle: firstComicTitle,
      lastFirstChapterCount: count,
      detectedFirstComicId: firstComicId.trim(),
      detectedFirstComicTitle: firstComicTitle,
      detectedFirstChapterCount: count,
      cover: cover,
      hasUpdate: false,
      lastCheckFailed: false,
      updateTime: now,
      deleted: false,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
      schemaVersion: 1,
    );
    await SearchSubscriptionService.instance.putSubscription(entity);
    _replaceInState(entity);
    return entity;
  }

  /// 软删除：只置 `deleted = true`，保证云同步能把删除传出去。
  Future<void> removeSubscription(SearchSubscription subscription) async {
    if (subscription.deleted) return;
    final now = DateTime.now().toUtc();
    final removed = subscription.copyWith(deleted: true, updatedAt: now);
    await SearchSubscriptionService.instance.putSubscription(removed);
    _replaceInState(removed);
  }

  /// 全部标为已读：把基线对齐到检测到的状态并清掉红点。
  Future<void> markAllAsRead() async {
    final now = DateTime.now().toUtc();
    var changed = false;
    final newItems = <SearchSubscription>[];
    for (final item in state.items) {
      final marked = resolveSearchSubscriptionRead(item, now);
      if (marked == null) {
        newItems.add(item);
        continue;
      }
      changed = true;
      await SearchSubscriptionService.instance.putSubscription(marked);
      newItems.add(marked);
    }
    if (!changed || isClosed) return;
    emit(state.copyWith(items: newItems, revision: state.revision + 1));
  }

  /// 巡检全部订阅，返回本轮新出现更新的条数（已经红着的不重复计数）。
  Future<int> checkUpdates() async {
    if (state.isCheckingUpdates) {
      return 0;
    }
    emit(state.copyWith(isCheckingUpdates: true));

    var updateCount = 0;
    final subscriptions = state.items.where((item) => !item.deleted).toList();
    for (final subscription in subscriptions) {
      final result = await _checkSingle(subscription);
      if (result?.newlyUpdated == true) {
        updateCount++;
      }
    }

    if (isClosed) return updateCount;
    emit(state.copyWith(isCheckingUpdates: false));

    if (updateCount > 0) {
      try {
        await _notify(updateCount);
      } catch (e, s) {
        logger.e('搜索订阅更新通知失败', error: e, stackTrace: s);
      }
    }
    return updateCount;
  }

  /// 单条巡检（卡片上的刷新按钮）：不发通知，返回是否处于有更新状态。
  Future<bool> checkUpdateForItem(SearchSubscription subscription) async {
    final result = await _checkSingle(subscription);
    return result?.subscription.hasUpdate ?? subscription.hasUpdate;
  }

  Future<SearchSubscriptionCheckResult?> _checkSingle(
    SearchSubscription subscription,
  ) async {
    // 插件被禁用 / 删除 / 卸载：整条跳过，不改基线也不抛，别让一条订阅
    // 卡住整轮巡检。
    if (!_gateway.isPluginAvailable(subscription.source)) {
      logger.d('搜索订阅跳过不可用插件 ${subscription.source}');
      return null;
    }

    List<UnifiedComicListItem> page;
    try {
      page = await _gateway.fetchFirstPage(subscription);
    } catch (e, s) {
      logger.w('搜索订阅巡检异常 ${subscription.source}', error: e, stackTrace: s);
      page = const <UnifiedComicListItem>[];
    }

    final first = page.isEmpty ? null : page.first;
    int? chapterCount;
    if (first != null) {
      chapterCount = await _fetchChapterCountQuietly(
        subscription.source,
        first.id,
      );
    }

    final now = DateTime.now().toUtc();
    final result = resolveSearchSubscriptionCheck(
      subscription: subscription,
      firstComic: first,
      firstChapterCount: chapterCount,
      now: now,
    );
    await SearchSubscriptionService.instance.putSubscription(
      result.subscription,
    );
    _replaceInState(result.subscription);
    return result;
  }

  Future<int?> _fetchChapterCountQuietly(String source, String comicId) async {
    try {
      return await _gateway.fetchChapterCount(source, comicId);
    } catch (e, s) {
      logger.w('搜索订阅详情获取失败 $source:$comicId', error: e, stackTrace: s);
      return null;
    }
  }

  /// 进结果页即确认：第 1 页加载成功且过滤后非空时调用，清掉红点。
  ///
  /// 章节数没传时先在后台解析一次：先用检测值兜底，实在拿不到就保留原基线，
  /// 不让封面/红点确认把「最新话数」写小。
  Future<SearchSubscription?> syncSubscriptionFromSearchPage({
    required String source,
    required String keyword,
    required Map<String, dynamic> inputExtern,
    required UnifiedComicListItem? firstFilteredComic,
    int? firstChapterCount,
  }) async {
    if (firstFilteredComic == null) return null;

    final normalizedSource = source.trim();
    final normalizedKeyword = keyword.trim();
    final normalizedExtern = Map<String, dynamic>.from(inputExtern);
    final uniqueKey = searchSubscriptionUniqueKey(
      normalizedSource,
      normalizedKeyword,
      normalizedExtern,
    );
    var subscription = state.byKey(uniqueKey);
    if (subscription == null) {
      // 内存状态可能落后（别的设备刚同步过来），回库再确认一次。
      try {
        subscription = await SearchSubscriptionService.instance.getByKey(
          uniqueKey,
        );
      } catch (e, s) {
        logger.w('搜索订阅回库查询失败', error: e, stackTrace: s);
        return null;
      }
    }
    if (subscription == null || subscription.deleted) return null;

    var chapterCount = firstChapterCount;
    if (chapterCount == null &&
        (firstFilteredComic.id.trim() != subscription.detectedFirstComicId ||
            subscription.detectedFirstChapterCount <= 0)) {
      chapterCount = await _fetchChapterCountQuietly(
        subscription.source,
        firstFilteredComic.id,
      );
    }

    final updated = resolveSearchSubscriptionSyncFromPage(
      subscription: subscription,
      firstComic: firstFilteredComic,
      firstChapterCount: chapterCount,
      now: DateTime.now().toUtc(),
    );
    if (updated == null) return null;
    await SearchSubscriptionService.instance.putSubscription(updated);
    _replaceInState(updated);
    return updated;
  }

  /// 内存状态里按 uniqueKey 覆盖或插入一条（只影响未删除项）。
  void _replaceInState(SearchSubscription subscription) {
    if (isClosed) return;
    final newItems = List<SearchSubscription>.from(state.items);
    final index = newItems.indexWhere(
      (item) => item.uniqueKey == subscription.uniqueKey,
    );
    if (index >= 0) {
      newItems[index] = subscription;
    } else {
      newItems.add(subscription);
    }
    emit(
      state.copyWith(
        status: SearchSubscriptionStatus.success,
        items: newItems,
        revision: state.revision + 1,
      ),
    );
  }

  /// 单元测试专用：直接注入内存状态，跳过数据库加载。
  @visibleForTesting
  void emitForTest(SearchSubscriptionState next) => emit(next);
}
