import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/visora_notification.dart';
import '../services/auth_service.dart';
import '../services/notification_service.dart';
import '../services/visora_api_client.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.notificationService,
    required this.onUnreadCountChanged,
  });

  final NotificationService notificationService;
  final ValueChanged<int> onUnreadCountChanged;

  @override
  State<NotificationsScreen> createState() => NotificationsScreenState();
}

class NotificationsScreenState extends State<NotificationsScreen> {
  NotificationFilter _filter = NotificationFilter.all;
  List<VisoraNotification> _notifications = <VisoraNotification>[];
  int _unreadCount = 0;
  String? _error;
  String? _busyNotificationId;
  bool _loading = true;
  bool _markingAll = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadNotifications());
  }

  Future<void> refresh() => _loadNotifications();

  Future<void> _loadNotifications() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final NotificationPageData data = await widget.notificationService
          .loadNotifications(_filter);
      if (!mounted) return;
      setState(() {
        _notifications = data.notifications;
        _unreadCount = data.unreadCount;
        _loading = false;
      });
      widget.onUnreadCountChanged(data.unreadCount);
    } on VisoraApiException catch (error) {
      _setLoadError(error.message);
    } on AuthServiceException catch (error) {
      _setLoadError(error.message);
    }
  }

  void _setLoadError(String message) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _loading = false;
    });
  }

  Future<void> _markRead(VisoraNotification notification) async {
    if (notification.isRead || _busyNotificationId != null) return;
    setState(() {
      _busyNotificationId = notification.id;
      _error = null;
    });
    try {
      final NotificationReadResult result = await widget.notificationService
          .markAsRead(notification.id);
      if (!mounted) return;
      setState(() {
        _unreadCount = result.unreadCount;
        if (_filter == NotificationFilter.unread) {
          _notifications = _notifications
              .where((VisoraNotification item) => item.id != notification.id)
              .toList(growable: false);
        } else {
          _notifications = _notifications
              .map(
                (VisoraNotification item) =>
                    item.id == notification.id ? result.notification : item,
              )
              .toList(growable: false);
        }
        _busyNotificationId = null;
      });
      widget.onUnreadCountChanged(result.unreadCount);
    } on VisoraApiException catch (error) {
      _setMutationError(error.message);
    } on AuthServiceException catch (error) {
      _setMutationError(error.message);
    }
  }

  Future<void> _markAllRead() async {
    if (_unreadCount == 0 || _markingAll) return;
    setState(() {
      _markingAll = true;
      _error = null;
    });
    try {
      final NotificationReadAllResult result = await widget.notificationService
          .markAllAsRead();
      if (!mounted) return;
      setState(() {
        _notifications = _filter == NotificationFilter.unread
            ? <VisoraNotification>[]
            : _notifications
                  .map(
                    (VisoraNotification item) =>
                        item.isRead ? item : item.markReadAt(result.readAt),
                  )
                  .toList(growable: false);
        _unreadCount = result.unreadCount;
        _markingAll = false;
      });
      widget.onUnreadCountChanged(result.unreadCount);
    } on VisoraApiException catch (error) {
      _setMarkAllError(error.message);
    } on AuthServiceException catch (error) {
      _setMarkAllError(error.message);
    }
  }

  void _setMutationError(String message) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _busyNotificationId = null;
    });
  }

  void _setMarkAllError(String message) {
    if (!mounted) return;
    setState(() {
      _error = message;
      _markingAll = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    return RefreshIndicator(
      onRefresh: _loadNotifications,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Notifications',
                            style: theme.textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _unreadCount == 0
                                ? 'You are all caught up.'
                                : '$_unreadCount unread '
                                      '${_unreadCount == 1 ? 'notification' : 'notifications'}.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Refresh notifications',
                      onPressed: _loading ? null : _loadNotifications,
                      icon: const Icon(Icons.refresh_rounded),
                    ),
                    if (_unreadCount > 0)
                      TextButton.icon(
                        onPressed: _markingAll || _loading
                            ? null
                            : _markAllRead,
                        icon: _markingAll
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.done_all_rounded),
                        label: const Text('Mark all read'),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  children: NotificationFilter.values
                      .map(
                        (NotificationFilter filter) => ChoiceChip(
                          label: Text(filter.label),
                          selected: filter == _filter,
                          onSelected: (bool selected) {
                            if (!selected || filter == _filter) return;
                            setState(() => _filter = filter);
                            unawaited(_loadNotifications());
                          },
                        ),
                      )
                      .toList(growable: false),
                ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: 14),
                  _NotificationError(
                    message: _error!,
                    onRetry: _loadNotifications,
                  ),
                ],
                const SizedBox(height: 14),
                if (_loading && _notifications.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 56),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_notifications.isEmpty)
                  _EmptyNotifications(filter: _filter)
                else
                  ..._notifications.map(
                    (VisoraNotification notification) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _NotificationCard(
                        notification: notification,
                        isBusy: _busyNotificationId == notification.id,
                        onMarkRead: () => _markRead(notification),
                      ),
                    ),
                  ),
                const SizedBox(height: 20),
                Text(
                  'Notifications are delivered to your account from the Visora server.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notification,
    required this.isBusy,
    required this.onMarkRead,
  });

  final VisoraNotification notification;
  final bool isBusy;
  final VoidCallback onMarkRead;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme colors = theme.colorScheme;
    final IconData icon = switch (notification.type) {
      VisoraNotificationType.visitorRequest => Icons.pending_actions_rounded,
      VisoraNotificationType.visitorApproved => Icons.check_circle_outline,
      VisoraNotificationType.visitorRejected => Icons.cancel_outlined,
      VisoraNotificationType.visitorCheckIn => Icons.login_rounded,
      VisoraNotificationType.visitorCheckOut => Icons.logout_rounded,
      VisoraNotificationType.visitorArrival => Icons.schedule_rounded,
      VisoraNotificationType.incidentReported => Icons.warning_amber_rounded,
      VisoraNotificationType.incidentUpdated => Icons.assignment_turned_in_outlined,
    };
    return Card(
      color: notification.isRead
          ? null
          : colors.primaryContainer.withValues(alpha: 0.42),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            CircleAvatar(
              backgroundColor: notification.isRead
                  ? colors.surfaceContainerHighest
                  : colors.primary.withValues(alpha: 0.12),
              child: Icon(
                icon,
                color: notification.isRead
                    ? colors.onSurfaceVariant
                    : colors.primary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          notification.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: notification.isRead
                                ? FontWeight.w500
                                : FontWeight.w700,
                          ),
                        ),
                      ),
                      if (!notification.isRead)
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: colors.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(notification.message, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 8),
                  Text(
                    _formatDateTime(notification.createdAt),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (!notification.isRead)
              IconButton(
                tooltip: 'Mark as read',
                onPressed: isBusy ? null : onMarkRead,
                icon: isBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.mark_email_read_outlined),
              ),
          ],
        ),
      ),
    );
  }

  String _formatDateTime(DateTime value) {
    final DateTime local = value.toLocal();
    final String day = local.day.toString().padLeft(2, '0');
    final String month = local.month.toString().padLeft(2, '0');
    final String minute = local.minute.toString().padLeft(2, '0');
    final String period = local.hour < 12 ? 'AM' : 'PM';
    final int hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    return '$day/$month/${local.year} · $hour12:$minute $period';
  }
}

class _NotificationError extends StatelessWidget {
  const _NotificationError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final Color error = Theme.of(context).colorScheme.error;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.error_outline_rounded, color: error),
          const SizedBox(width: 10),
          Expanded(
            child: Text(message, style: TextStyle(color: error)),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

class _EmptyNotifications extends StatelessWidget {
  const _EmptyNotifications({required this.filter});

  final NotificationFilter filter;

  @override
  Widget build(BuildContext context) {
    final String message = switch (filter) {
      NotificationFilter.all => 'No notifications yet.',
      NotificationFilter.unread => 'No unread notifications.',
      NotificationFilter.read => 'No read notifications.',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 60),
      child: Column(
        children: <Widget>[
          Icon(
            Icons.notifications_none_rounded,
            size: 44,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(message, style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
    );
  }
}
