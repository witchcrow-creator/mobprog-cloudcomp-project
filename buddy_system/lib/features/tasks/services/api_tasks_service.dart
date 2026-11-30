import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../config/app_config.dart';
import '../../models/task_model.dart';

class TaskActionResult {
  final bool success;
  final String message;
  final TaskModel? task;

  const TaskActionResult({
    required this.success,
    required this.message,
    this.task,
  });

  factory TaskActionResult.success({
    required String message,
    TaskModel? task,
  }) {
    return TaskActionResult(success: true, message: message, task: task);
  }

  factory TaskActionResult.failure(String message) {
    return TaskActionResult(success: false, message: message);
  }
}

class ApiTasksService {
  static const String _localTasksPrefix = 'buddysystem_tasks_';
  static const String _customCategoriesPrefix = 'buddysystem_categories_';

  static const List<String> defaultCategories = [
    'School',
    'Work',
    'Physical Activity',
    'Personal',
    'Others',
  ];

  Future<List<String>> loadCategories(String userUuid) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getStringList('$_customCategoriesPrefix$userUuid') ?? [];
    final combined = <String>[...defaultCategories];
    for (final cat in saved) {
      if (!combined.any((c) => c.toLowerCase() == cat.toLowerCase())) {
        combined.add(cat);
      }
    }
    return combined;
  }

  Future<void> saveCustomCategory(String userUuid, String category) async {
    final trimmed = category.trim();
    if (trimmed.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    final existing =
        prefs.getStringList('$_customCategoriesPrefix$userUuid') ?? [];
    if (!existing.any((c) => c.toLowerCase() == trimmed.toLowerCase()) &&
        !defaultCategories.any((c) => c.toLowerCase() == trimmed.toLowerCase())) {
      existing.add(trimmed);
      await prefs.setStringList('$_customCategoriesPrefix$userUuid', existing);
    }
  }

  Future<List<TaskModel>> getTasks({required String userUuid}) async {
    try {
      final uri = Uri.https(
        AppConfig.apiUrl,
        '${AppConfig.stage}/tasks',
        {'userUuid': userUuid},
      );

      final response = await http.get(
        uri,
        headers: {'Content-Type': 'application/json'},
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        if (decoded['tasks'] is List) {
          final remoteTasks = (decoded['tasks'] as List)
              .map((item) => TaskModel.fromJson(item as Map<String, dynamic>))
              .toList();
          await _cacheTasksLocally(userUuid, remoteTasks);
          return remoteTasks;
        }
      }
    } catch (_) {
      // Fallback to local cache if backend endpoint is not yet deployed
    }

    return _loadLocalTasks(userUuid);
  }

  Future<TaskActionResult> createTask({
    required String userUuid,
    required String title,
    required String description,
    required String category,
    required DateTime dueDate,
  }) async {
    final nowIso = DateTime.now().toIso8601String();
    final generatedId = 'task_${DateTime.now().millisecondsSinceEpoch}';

    final newTask = TaskModel(
      taskId: generatedId,
      userUuid: userUuid,
      title: title.trim(),
      description: description.trim(),
      category: category.trim(),
      dueDate: dueDate,
      isCompleted: false,
      createdAt: nowIso,
    );

    try {
      final uri = Uri.https(
        AppConfig.apiUrl,
        '${AppConfig.stage}/tasks',
      );

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(newTask.toJson()),
      );

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final saved = decoded['data'] is Map<String, dynamic>
            ? TaskModel.fromJson(decoded['data'] as Map<String, dynamic>)
            : newTask;
        await _upsertLocalTask(userUuid, saved);
        return TaskActionResult.success(
          message: decoded['message']?.toString() ?? 'Task logged!',
          task: saved,
        );
      }
    } catch (_) {
      // Save locally so offline/demo flow continues smoothly
    }

    await _upsertLocalTask(userUuid, newTask);
    return TaskActionResult.success(
      message: 'Task logged!',
      task: newTask,
    );
  }

  Future<TaskActionResult> updateTaskStatus({
    required TaskModel task,
    required bool isCompleted,
  }) async {
    final updatedTask = task.copyWith(isCompleted: isCompleted);

    try {
      final uri = Uri.https(
        AppConfig.apiUrl,
        '${AppConfig.stage}/tasks/update',
      );

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'taskId': updatedTask.taskId,
          'userUuid': updatedTask.userUuid,
          'isCompleted': updatedTask.isCompleted,
          'status': updatedTask.statusLabel,
        }),
      );

      if (response.statusCode == 200) {
        await _upsertLocalTask(updatedTask.userUuid, updatedTask);
        return TaskActionResult.success(
          message: isCompleted
              ? 'Task marked as Complete!'
              : 'Task moved back to ${updatedTask.statusLabel}.',
          task: updatedTask,
        );
      }
    } catch (_) {
      // Local fallback
    }

    await _upsertLocalTask(updatedTask.userUuid, updatedTask);
    return TaskActionResult.success(
      message: isCompleted
          ? 'Task marked as Complete!'
          : 'Task marked as ${updatedTask.statusLabel}.',
      task: updatedTask,
    );
  }

  Future<TaskActionResult> deleteTask({
    required String userUuid,
    required String taskId,
  }) async {
    try {
      final uri = Uri.https(
        AppConfig.apiUrl,
        '${AppConfig.stage}/tasks/delete',
      );

      await http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'userUuid': userUuid, 'taskId': taskId}),
      );
    } catch (_) {
      // Local fallback
    }

    final current = await _loadLocalTasks(userUuid);
    current.removeWhere((t) => t.taskId == taskId);
    await _cacheTasksLocally(userUuid, current);

    return TaskActionResult.success(message: 'Task deleted.');
  }

  Future<List<TaskModel>> _loadLocalTasks(String userUuid) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('$_localTasksPrefix$userUuid');
    if (raw == null || raw.isEmpty) {
      return [];
    }
    final list = jsonDecode(raw) as List<dynamic>;
    return list
        .map((item) => TaskModel.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> _cacheTasksLocally(
    String userUuid,
    List<TaskModel> tasks,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(tasks.map((t) => t.toJson()).toList());
    await prefs.setString('$_localTasksPrefix$userUuid', encoded);
  }

  Future<void> _upsertLocalTask(String userUuid, TaskModel task) async {
    final current = await _loadLocalTasks(userUuid);
    final index = current.indexWhere((t) => t.taskId == task.taskId);
    if (index >= 0) {
      current[index] = task;
    } else {
      current.insert(0, task);
    }
    await _cacheTasksLocally(userUuid, current);
  }
}