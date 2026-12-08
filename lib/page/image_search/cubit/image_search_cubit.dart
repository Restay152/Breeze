import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:uuid/uuid.dart';
import 'package:zephyr/page/image_search/models/image_search_result.dart';
import 'package:zephyr/page/image_search/service/image_search_history.dart';
import 'package:zephyr/page/image_search/service/image_search_service.dart';
import 'package:zephyr/util/json/json_value.dart';

part 'image_search_cubit.freezed.dart';

enum ImageSearchPhase {
  idle,
  preparing,
  uploading,
  queued,
  running,
  completed,
  failed,
}

@freezed
abstract class ImageSearchState with _$ImageSearchState {
  const factory ImageSearchState({
    @Default(ImageSearchPhase.idle) ImageSearchPhase phase,
    SearchImage? image,
    String? jobId,
    String? error,
    @Default(false) bool strict,
    @Default(true) bool resize,
    @Default(false) bool partial,
    @Default([]) List<ImageSearchItem> items,
    @Default([]) List<String> warnings,
  }) = _ImageSearchState;
}

class ImageSearchCubit extends Cubit<ImageSearchState> {
  ImageSearchCubit({
    required this.api,
    this.providerId = imageSearchPluginId,
    this.history,
    this.onHistoryError,
    this.prepareImage = prepareSearchImage,
    this.pollInterval = const Duration(seconds: 2),
    this.timeout = const Duration(seconds: 120),
    DateTime Function()? now,
    Future<void> Function(Duration)? sleep,
  }) : _now = now ?? DateTime.now,
       _sleep = sleep ?? Future<void>.delayed,
       super(const ImageSearchState());
  final ImageSearchApi api;
  final String providerId;
  final ImageSearchHistoryStore? history;
  final void Function()? onHistoryError;
  final Future<SearchImage> Function(String) prepareImage;
  final Duration pollInterval;
  final Duration timeout;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _sleep;
  int _generation = 0;
  bool get busy => const {
    ImageSearchPhase.preparing,
    ImageSearchPhase.uploading,
    ImageSearchPhase.queued,
    ImageSearchPhase.running,
  }.contains(state.phase);

  void configure({bool? strict, bool? resize}) {
    if (busy) return;
    emit(
      state.copyWith(
        strict: strict ?? state.strict,
        resize: resize ?? state.resize,
        jobId: null,
        phase: ImageSearchPhase.idle,
        items: [],
        warnings: [],
        partial: false,
        error: null,
      ),
    );
  }

  Future<void> selectPath(String path) async {
    final generation = ++_generation;
    emit(
      state.copyWith(
        phase: ImageSearchPhase.preparing,
        error: null,
        items: [],
        jobId: null,
        image: null,
        warnings: [],
        partial: false,
      ),
    );
    try {
      final image = await prepareImage(path);
      if (!_active(generation)) return;
      await search(image);
    } catch (error) {
      if (_active(generation)) {
        emit(
          state.copyWith(
            phase: ImageSearchPhase.failed,
            error: _message(error),
          ),
        );
      }
    }
  }

  Future<void> search(SearchImage image, {bool resume = false}) async {
    final generation = ++_generation;
    final oldJobId = resume ? state.jobId : null;
    final jobId = oldJobId ?? const Uuid().v4();
    final strict = state.strict;
    final resize = state.resize;
    emit(
      state.copyWith(
        image: image,
        jobId: jobId,
        phase: ImageSearchPhase.uploading,
        error: null,
        items: [],
        warnings: [],
        partial: false,
      ),
    );
    final deadline = _now().add(timeout);
    Future<Map<String, dynamic>> bounded(
      Future<Map<String, dynamic>> Function() operation,
    ) {
      final remaining = deadline.difference(_now());
      if (remaining <= Duration.zero) throw TimeoutException('搜索超时，请重试查询任务进度。');
      return operation().timeout(remaining);
    }

    try {
      Map<String, dynamic> status;
      if (oldJobId != null) {
        status = await bounded(() => api.poll(jobId));
      } else {
        try {
          status = await bounded(
            () => api.start(jobId, image, strict: strict, resize: resize),
          );
        } catch (_) {
          if (!_active(generation)) return;
          // 上传应答丢失时先查询原任务，避免重复提交。
          status = await bounded(() => api.poll(jobId));
          if (status['state'] == 'not_found') rethrow;
        }
      }
      if (!_active(generation)) return;
      if (status['state'] == 'not_found') {
        status = await bounded(
          () => api.start(jobId, image, strict: strict, resize: resize),
        );
      }
      while (_active(generation)) {
        switch (status['state']) {
          case 'completed':
            final completed = state.copyWith(
              phase: ImageSearchPhase.completed,
              items: asJsonListOfMaps(status['items'])
                  .map(ImageSearchItem.fromMap)
                  .toList(),
              warnings: asJsonList(status['warnings'])
                  .whereType<String>()
                  .toList(),
              partial: status['partial'] == true,
            );
            emit(completed);
            try {
              await history?.save(
                ImageSearchHistoryEntry(
                  jobId: jobId,
                  providerId: providerId,
                  completedAt: _now(),
                  strict: strict,
                  resize: resize,
                  partial: completed.partial,
                  items: completed.items,
                  warnings: completed.warnings,
                ),
                image: image.bytes,
              );
            } catch (_) {
              if (_active(generation)) onHistoryError?.call();
            }
            return;
          case 'failed':
            throw StateError(status['message']?.toString() ?? '搜图失败。');
          case 'queued':
          case 'uploading':
          case 'running':
            emit(
              state.copyWith(
                phase: status['state'] == 'queued'
                    ? ImageSearchPhase.queued
                    : ImageSearchPhase.running,
              ),
            );
          default:
            throw const FormatException('搜图服务状态无效。');
        }
        if (_now().isAfter(deadline)) throw TimeoutException('搜索超时，请重试查询任务进度。');
        await _sleep(pollInterval);
        if (!_active(generation)) return;
        status = await bounded(() => api.poll(jobId));
      }
    } catch (error) {
      if (_active(generation)) {
        emit(
          state.copyWith(
            phase: ImageSearchPhase.failed,
            error: _message(error),
          ),
        );
      }
    }
  }

  Future<void> retry() async {
    final image = state.image;
    if (image != null) await search(image, resume: true);
  }

  void restoreHistory(ImageSearchHistoryEntry entry) {
    if (entry.providerId != providerId) return;
    ++_generation;
    emit(
      ImageSearchState(
        phase: ImageSearchPhase.completed,
        strict: entry.strict,
        resize: entry.resize,
        partial: entry.partial,
        items: entry.items,
        warnings: entry.warnings,
      ),
    );
  }

  void cancel() {
    ++_generation;
    if (!isClosed) {
      emit(state.copyWith(phase: ImageSearchPhase.idle, error: null));
    }
  }

  bool _active(int generation) => !isClosed && generation == _generation;
  String _message(Object error) => error.toString().replaceFirst(
    RegExp(r'^(Bad state: |FormatException: |TimeoutException[^:]*: )'),
    '',
  );
  @override
  Future<void> close() {
    ++_generation;
    return super.close();
  }
}
