import 'dart:io';

import 'package:get/get.dart';

import '../../data/models/saved_project.dart';
import 'storage_service.dart';

/// The edits in progress, kept between sessions.
///
/// Keyed by the file the edit was opened on: one project per source, which is
/// how a reopened clip finds its own work without anyone having to name it or
/// pick it out of a list.
class ProjectService extends GetxService {
  final StorageService _storage = StorageService();

  /// Newest first, which is the order anyone looks for their own work in.
  final RxList<SavedProject> projects = <SavedProject>[].obs;

  Future<ProjectService> init() async {
    _load();
    return this;
  }

  void _load() {
    final records = _storage.readRecords(StorageService.projectsKey);
    final loaded = <SavedProject>[];
    for (final record in records) {
      try {
        loaded.add(SavedProject.fromJson(record));
      } on Object {
        // A record written by an older shape is dropped rather than allowed to
        // take the whole list down with it.
        continue;
      }
    }
    loaded.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    projects.assignAll(loaded);
  }

  SavedProject? forItem(String itemPath) =>
      projects.firstWhereOrNull((p) => p.itemPath == itemPath);

  /// Write an edit down, replacing whatever was there for the same source.
  ///
  /// An untouched clip is removed rather than stored: otherwise the list fills
  /// up with every video anyone ever opened and glanced at.
  Future<void> save(SavedProject project) async {
    if (!project.isWorthKeeping) {
      await forget(project.itemPath);
      return;
    }

    final next = projects.where((p) => p.itemPath != project.itemPath).toList()
      ..insert(0, project);
    await _write(next);
  }

  Future<void> forget(String itemPath) async {
    if (!projects.any((p) => p.itemPath == itemPath)) return;
    await _write(projects.where((p) => p.itemPath != itemPath).toList());
  }

  /// Drop projects whose source has gone. A project without its clip cannot be
  /// opened, and offering it is worse than not listing it.
  Future<void> prune() async {
    final alive = <SavedProject>[];
    for (final project in projects) {
      if (await File(project.itemPath).exists()) alive.add(project);
    }
    if (alive.length != projects.length) await _write(alive);
  }

  Future<void> _write(List<SavedProject> next) async {
    next.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    projects.assignAll(next);
    await _storage.writeRecords(
      StorageService.projectsKey,
      next.map((p) => p.toJson()).toList(),
    );
  }
}
