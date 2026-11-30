import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../config/app_config.dart';
import '../../../core/widgets/app_branding.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../auth/providers/auth_provider.dart';
import '../../models/task_model.dart';
import '../../tasks/providers/tasks_provider.dart';
import '../../tasks/screens/task_reports_screen.dart';
import '../../tasks/widgets/add_task_sheet.dart';

enum _AccountMenuAction { profile, friends, theme, logout }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedNavIndex = 0;
  bool _didInitialLoad = false;
  final TextEditingController _searchController = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInitialLoad) {
      _didInitialLoad = true;
      final user = context.read<AuthProvider>().currentUser;
      if (user != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            context.read<TasksProvider>().loadTasksAndCategories(user.uuid);
          }
        });
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleLogout(BuildContext context) async {
    final confirmed = await AppDialogs.showConfirmation(
      context: context,
      title: 'Logout Confirmation',
      message: 'Are you sure you want to log out?',
      confirmLabel: 'Log Out',
      isDestructive: true,
    );

    if (!confirmed || !context.mounted) return;

    await context.read<AuthProvider>().logout();
    if (!context.mounted) return;

    Navigator.of(context).pushNamedAndRemoveUntil(
      AppRoutes.login,
      (route) => false,
    );
  }

  Future<void> _showCreateCategoryDialog(String userUuid) async {
    final controller = TextEditingController();
    final created = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Task Category'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'e.g., Fitness, Org Work, Thesis',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (created == null || created.isEmpty || !mounted) return;

    final added = await context.read<TasksProvider>().addCustomCategory(
          userUuid: userUuid,
          categoryName: created,
        );

    if (!mounted) return;
    if (added) {
      AppSnackBar.showSuccess(context, 'Category "$created" added.');
    } else {
      AppSnackBar.showError(context, 'Category already exists or is invalid.');
    }
  }

  void _openAddTaskSheet(String userUuid) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => AddTaskSheet(userUuid: userUuid),
    );
  }

  Color _statusColor(TaskStatusTag tag) {
    switch (tag) {
      case TaskStatusTag.complete:
        return AppColors.success;
      case TaskStatusTag.pastDue:
        return AppColors.error;
      case TaskStatusTag.incomplete:
        return AppColors.warning;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final authProvider = context.watch<AuthProvider>();
    final tasksProvider = context.watch<TasksProvider>();
    final user = authProvider.currentUser;
    final isDark = theme.brightness == Brightness.dark;
    final secondaryTextColor =
        isDark ? AppColors.darkTextSec : AppColors.lightTextSec;

    return Scaffold(
      appBar: AppBar(
        title: Text(_selectedNavIndex == 0 ? 'My Tasks' : 'Task Reports'),
        actions: [
          PopupMenuButton<_AccountMenuAction>(
            icon: const Icon(Icons.account_circle_outlined),
            tooltip: 'Account menu',
            onSelected: (action) {
              switch (action) {
                case _AccountMenuAction.profile:
                  Navigator.of(context).pushNamed(AppRoutes.profile);
                  break;
                case _AccountMenuAction.friends:
                  Navigator.of(context).pushNamed(AppRoutes.friends);
                  break;
                case _AccountMenuAction.theme:
                  Navigator.of(context).pushNamed(AppRoutes.themeSettings);
                  break;
                case _AccountMenuAction.logout:
                  _handleLogout(context);
                  break;
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: _AccountMenuAction.profile,
                child: ListTile(
                  leading: Icon(Icons.person_outline_rounded),
                  title: Text('Profile'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: _AccountMenuAction.friends,
                child: ListTile(
                  leading: Icon(Icons.people_outline_rounded),
                  title: Text('Friends'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: _AccountMenuAction.theme,
                child: ListTile(
                  leading: Icon(Icons.brightness_6_outlined),
                  title: Text('Theme Settings'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuDivider(),
              PopupMenuItem(
                value: _AccountMenuAction.logout,
                child: ListTile(
                  leading: Icon(Icons.logout_rounded),
                  title: Text('Logout'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      body: user == null
          ? const Center(child: Text('Please log in to manage your tasks.'))
          : _selectedNavIndex == 1
              ? const TaskReportsView()
              : RefreshIndicator(
                  onRefresh: () =>
                      tasksProvider.loadTasksAndCategories(user.uuid),
                  child: ListView(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    children: [
                      TextField(
                        controller: _searchController,
                        decoration: InputDecoration(
                          hintText: 'Search tasks or categories...',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_rounded),
                                  onPressed: () {
                                    _searchController.clear();
                                    tasksProvider.setSearchQuery('');
                                    setState(() {});
                                  },
                                )
                              : null,
                        ),
                        onChanged: (val) {
                          tasksProvider.setSearchQuery(val);
                          setState(() {});
                        },
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      // Status Filter Chips
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            FilterChip(
                              label: Text('All (${tasksProvider.totalCount})'),
                              selected:
                                  tasksProvider.selectedStatusFilter == null,
                              onSelected: (_) =>
                                  tasksProvider.setStatusFilter(null),
                            ),
                            const SizedBox(width: 8),
                            FilterChip(
                              label: Text(
                                'Incomplete (${tasksProvider.incompleteCount})',
                              ),
                              selected: tasksProvider.selectedStatusFilter ==
                                  TaskStatusTag.incomplete,
                              onSelected: (_) => tasksProvider
                                  .setStatusFilter(TaskStatusTag.incomplete),
                            ),
                            const SizedBox(width: 8),
                            FilterChip(
                              label: Text(
                                'Past Due (${tasksProvider.pastDueCount})',
                              ),
                              selected: tasksProvider.selectedStatusFilter ==
                                  TaskStatusTag.pastDue,
                              onSelected: (_) => tasksProvider
                                  .setStatusFilter(TaskStatusTag.pastDue),
                            ),
                            const SizedBox(width: 8),
                            FilterChip(
                              label: Text(
                                'Complete (${tasksProvider.completeCount})',
                              ),
                              selected: tasksProvider.selectedStatusFilter ==
                                  TaskStatusTag.complete,
                              onSelected: (_) => tasksProvider
                                  .setStatusFilter(TaskStatusTag.complete),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Category Filter Chips + Add Custom Category button
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            ChoiceChip(
                              label: const Text('All Categories'),
                              selected:
                                  tasksProvider.selectedCategoryFilter == 'All',
                              onSelected: (_) =>
                                  tasksProvider.setCategoryFilter('All'),
                            ),
                            const SizedBox(width: 8),
                            ...tasksProvider.categories.map((cat) {
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(cat),
                                  selected:
                                      tasksProvider.selectedCategoryFilter ==
                                          cat,
                                  onSelected: (_) =>
                                      tasksProvider.setCategoryFilter(cat),
                                ),
                              );
                            }),
                            ActionChip(
                              avatar: const Icon(Icons.add_rounded, size: 16),
                              label: const Text('Category'),
                              onPressed: () =>
                                  _showCreateCategoryDialog(user.uuid),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (tasksProvider.isLoading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 32),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (tasksProvider.filteredTasks.isEmpty)
                        ThemeAwareCard(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Column(
                            children: [
                              Icon(
                                Icons.checklist_rounded,
                                size: 40,
                                color: secondaryTextColor,
                              ),
                              const SizedBox(height: AppSpacing.sm),
                              Text(
                                tasksProvider.totalCount == 0
                                    ? 'No tasks logged yet.'
                                    : 'No tasks match your current filters.',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                tasksProvider.totalCount == 0
                                    ? 'Tap "+ Log Task" below to add your first daily habit or task.'
                                    : 'Try clearing a status or category filter.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: secondaryTextColor,
                                ),
                              ),
                              if (tasksProvider.totalCount > 0) ...[
                                const SizedBox(height: AppSpacing.sm),
                                TextButton(
                                  onPressed: () {
                                    _searchController.clear();
                                    tasksProvider.resetFilters();
                                    setState(() {});
                                  },
                                  child: const Text('Reset Filters'),
                                ),
                              ],
                            ],
                          ),
                        )
                      else
                        ...tasksProvider.filteredTasks.map((task) {
                          final statusColor = _statusColor(task.statusTag);
                          final formattedDate =
                              DateFormat('MMM d, h:mm a').format(task.dueDate);

                          return Padding(
                            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                            child: ThemeAwareCard(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              borderColor: task.statusTag == TaskStatusTag.pastDue
                                  ? AppColors.error.withValues(alpha: 0.55)
                                  : null,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Checkbox(
                                    value: task.isCompleted,
                                    onChanged: (_) async {
                                      final res = await tasksProvider
                                          .toggleTaskCompletion(task);
                                      if (context.mounted && res.success) {
                                        AppSnackBar.showSuccess(
                                          context,
                                          res.message,
                                        );
                                      }
                                    },
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                task.title,
                                                style: theme
                                                    .textTheme.titleMedium
                                                    ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                  decoration: task.isCompleted
                                                      ? TextDecoration
                                                          .lineThrough
                                                      : null,
                                                ),
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 3,
                                              ),
                                              decoration: BoxDecoration(
                                                color: statusColor.withValues(
                                                  alpha: 0.14,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                                border: Border.all(
                                                  color: statusColor.withValues(
                                                    alpha: 0.4,
                                                  ),
                                                ),
                                              ),
                                              child: Text(
                                                task.statusLabel,
                                                style: theme
                                                    .textTheme.labelSmall
                                                    ?.copyWith(
                                                  color: statusColor,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (task.description.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            task.description,
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: secondaryTextColor,
                                            ),
                                          ),
                                        ],
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 4,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 8,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: AppColors.secondary
                                                    .withValues(alpha: 0.15),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                task.category,
                                                style: theme
                                                    .textTheme.labelSmall
                                                    ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.schedule_rounded,
                                                  size: 14,
                                                  color: secondaryTextColor,
                                                ),
                                                const SizedBox(width: 4),
                                                Text(
                                                  formattedDate,
                                                  style: theme
                                                      .textTheme.labelSmall
                                                      ?.copyWith(
                                                    color: secondaryTextColor,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Delete task',
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      size: 20,
                                      color: secondaryTextColor,
                                    ),
                                    onPressed: () async {
                                      final ok =
                                          await AppDialogs.showConfirmation(
                                        context: context,
                                        title: 'Delete Task',
                                        message:
                                            'Remove "${task.title}" from your tasks?',
                                        confirmLabel: 'Delete',
                                        isDestructive: true,
                                      );
                                      if (!ok || !context.mounted) return;
                                      final res =
                                          await tasksProvider.deleteTask(
                                        userUuid: user.uuid,
                                        taskId: task.taskId,
                                      );
                                      if (context.mounted && res.success) {
                                        AppSnackBar.showSuccess(
                                          context,
                                          res.message,
                                        );
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      const SizedBox(height: 72),
                    ],
                  ),
                ),
      floatingActionButton: user != null && _selectedNavIndex == 0
          ? FloatingActionButton.extended(
              onPressed: () => _openAddTaskSheet(user.uuid),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Log Task'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedNavIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedNavIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.checklist_outlined),
            selectedIcon: Icon(Icons.checklist_rounded),
            label: 'Tasks',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            selectedIcon: Icon(Icons.bar_chart_rounded),
            label: 'Reports',
          ),
        ],
      ),
    );
  }
}