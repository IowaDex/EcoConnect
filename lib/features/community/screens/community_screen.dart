import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/image_payload.dart';
import '../../../core/utils/paging.dart';
import '../../../core/widgets/app_bottom_nav.dart';
import '../../dashboard/widgets/role_top_bar.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/eco_card.dart';
import '../../../core/widgets/eco_page.dart';
import '../../../core/widgets/eco_pagination.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/image_picker_field.dart';
import '../../../core/widgets/status_badge.dart';
import '../../announcements/models/announcement.dart';
import '../../announcements/services/announcement_service.dart';
import '../../auth/providers/auth_provider.dart';
import '../../complaints/models/complaint.dart';
import '../../complaints/services/complaint_service.dart';
import '../../complaints/widgets/complaint_detail_sheet.dart';
import '../../events/models/community_event.dart';
import '../../events/services/event_service.dart';
import '../../user/widgets/profile_sheet.dart';
import '../models/community_post.dart';
import '../services/community_post_service.dart';

/// The four desks of the feed. Announcements and Events stay apart on purpose:
/// an official notice is not an invitation, and a resident looking for a
/// program to join should not have to scroll past a memo to find it.
enum CommunitySection { announcements, events, posts, complaints }

extension on CommunitySection {
  String get label => switch (this) {
    CommunitySection.announcements => 'Announcements',
    CommunitySection.events => 'Events',
    CommunitySection.posts => 'Posts',
    CommunitySection.complaints => 'Complaints',
  };

  IconData get icon => switch (this) {
    CommunitySection.announcements => Icons.campaign_outlined,
    CommunitySection.events => Icons.event_outlined,
    CommunitySection.posts => Icons.forum_outlined,
    CommunitySection.complaints => Icons.report_outlined,
  };
}

/// Barangay feed with four sections: official announcements, community
/// events, resident posts and the resident's own complaints. Everything
/// streams from Firestore, so a post made on another phone appears here
/// without refreshing.
class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});

  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  CommunitySection _section = CommunitySection.announcements;

  final _announcements = AnnouncementService();
  final _events = EventService();
  final _posts = CommunityPostService();
  final _complaints = ComplaintService();

  @override
  Widget build(BuildContext context) {
    final role = context.watch<AuthProvider?>()?.currentUser?.role;
    // Complaints are the resident's own thread. The desks answer them from
    // their own queue, so the tab would only ever be empty there.
    final sections = <CommunitySection>[
      CommunitySection.announcements,
      CommunitySection.events,
      CommunitySection.posts,
      if (role == null || role == UserRole.user) CommunitySection.complaints,
    ];
    // A role change can drop the tab that is currently open; fall back to the
    // first one instead of rendering a section that is no longer offered.
    final section = sections.contains(_section) ? _section : sections.first;

    return Scaffold(
      backgroundColor: AppColors.creamBright,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RoleTopBar(
              actions: [
                _HeaderAction(icon: Icons.edit_outlined, onTap: _openComposer),
              ],
            ),
            const EcoPageHeader(
              eyebrow: 'RESIDENT · COMMUNITY',
              title: 'Community',
              subtitle: 'Announcements, events and updates from your barangay.',
            ),
            _SectionTabs(
              sections: sections,
              selected: section,
              onSelect: (next) => setState(() => _section = next),
            ),
            const SizedBox(height: 12),
            Expanded(child: _body(section)),
          ],
        ),
      ),
      bottomNavigationBar: AppBottomNav(
        currentIndex: 2,
        onTap: (i) {
          switch (i) {
            case 0:
              context.go('/user');
            case 1:
              context.go('/my-requests');
            case 2:
              break;
            case 3:
              showProfileSheet(context);
          }
        },
        onAskAi: () => context.push('/ask-ai'),
      ),
    );
  }

  Widget _body(CommunitySection section) {
    switch (section) {
      case CommunitySection.announcements:
        return _AnnouncementsTab(service: _announcements);
      case CommunitySection.events:
        return _EventsTab(service: _events);
      case CommunitySection.posts:
        return _PostsTab(service: _posts, onCompose: _openComposer);
      case CommunitySection.complaints:
        return _ComplaintsTab(service: _complaints);
    }
  }

  Future<void> _openComposer() async {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null) return;
    final draft = await showModalBottomSheet<_PostDraft>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => const _ComposerSheet(),
    );
    if (draft == null || !mounted) return;
    try {
      await _posts.create(
        authorId: user.uid,
        authorName: user.displayName ?? 'Neighbor',
        authorRole: user.role.name,
        body: draft.body,
        image: draft.image,
      );
      if (!mounted) return;
      setState(() => _section = CommunitySection.posts);
      AppFeedback.success(context, 'Posted to the community');
    } catch (e) {
      if (mounted) AppFeedback.error(context, AppFeedback.describe(e));
    }
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(icon, size: 19, color: AppColors.inkMuted),
      ),
    );
  }
}

class _SectionTabs extends StatelessWidget {
  const _SectionTabs({
    required this.sections,
    required this.selected,
    required this.onSelect,
  });

  final List<CommunitySection> sections;
  final CommunitySection selected;
  final ValueChanged<CommunitySection> onSelect;

  @override
  Widget build(BuildContext context) {
    // A pill strip instead of a segmented box: four sections no longer fit a
    // phone width without truncating "Announcements", and a scrolling strip
    // keeps every label whole.
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        itemCount: sections.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final section = sections[i];
          final active = selected == section;
          return GestureDetector(
            onTap: () => onSelect(section),
            behavior: HitTestBehavior.opaque,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: active ? AppColors.forest : AppColors.cream,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: active
                      ? AppColors.forest
                      : AppColors.sage.withValues(alpha: 0.8),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    section.icon,
                    size: 14,
                    color: active ? AppColors.creamBright : AppColors.inkMuted,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    section.label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: active
                          ? AppColors.creamBright
                          : AppColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Complaints
// ---------------------------------------------------------------------------

/// The resident's own complaints, folded into the feed so a concern is filed
/// and followed up in the same place the resident already reads announcements
/// and joins events. City Hall answers here; the barangay keeps its own queue.
class _ComplaintsTab extends StatelessWidget {
  const _ComplaintsTab({required this.service});

  final ComplaintService service;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    if (user == null) {
      return const EmptyState(
        icon: Icons.report_outlined,
        title: 'Sign in to file a complaint',
        message: 'Complaints are tied to your account so City Hall can reply.',
      );
    }

    return StreamBuilder<List<Complaint>>(
      stream: service.watchMine(user.uid),
      builder: (context, snapshot) {
        final items = snapshot.data ?? const <Complaint>[];
        final open = items.where((item) => item.status.isOpen).length;

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      items.isEmpty
                          ? 'No complaints filed yet.'
                          : '$open open · ${items.length} total',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.inkMuted,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => context.push('/complaints/new'),
                    icon: const Icon(Icons.add_rounded, size: 15),
                    label: const Text(
                      'File a complaint',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.forest,
                      foregroundColor: AppColors.creamBright,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      minimumSize: const Size(0, 34),
                      shape: const StadiumBorder(),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(child: _list(context, snapshot, items)),
          ],
        );
      },
    );
  }

  Widget _list(
    BuildContext context,
    AsyncSnapshot<List<Complaint>> snapshot,
    List<Complaint> items,
  ) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const LoadingView(label: 'Loading complaints');
    }
    if (snapshot.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            AppFeedback.describe(snapshot.error!),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 10.5, color: AppColors.inkMuted),
          ),
        ),
      );
    }
    if (items.isEmpty) {
      return const EmptyState(
        icon: Icons.report_outlined,
        title: 'Nothing filed yet',
        message:
            'Missed collection, illegal dumping or a crew concern? File it here '
            'and City Hall will answer in this tab.',
      );
    }

    final user = context.read<AuthProvider>().currentUser;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final complaint = items[i];
        return EcoCard(
          onTap: () => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            builder: (_) => ComplaintDetailSheet(
              complaint: complaint,
              canRespond: false,
              byName: user?.displayName ?? 'Resident',
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    complaint.referenceNo,
                    style: const TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                      color: AppColors.moss,
                    ),
                  ),
                  const Spacer(),
                  StatusBadge(
                    label: complaint.status.label,
                    color: complaint.status.color,
                    compact: true,
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                complaint.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.darkGreen,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    complaint.category.icon,
                    size: 12,
                    color: AppColors.inkMuted,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      complaint.category.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9.5,
                        color: AppColors.inkMuted,
                      ),
                    ),
                  ),
                  Text(
                    timeAgo(complaint.createdAt),
                    style: const TextStyle(
                      fontSize: 9,
                      color: AppColors.inkMuted,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Announcements
// ---------------------------------------------------------------------------

class _AnnouncementsTab extends StatelessWidget {
  const _AnnouncementsTab({required this.service});

  final AnnouncementService service;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Announcement>>(
      stream: service.watchPublished(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingView(label: 'Loading announcements');
        }
        if (snapshot.hasError) {
          return Center(
            child: Text(
              AppFeedback.describe(snapshot.error!),
              style: const TextStyle(fontSize: 10.5, color: AppColors.inkMuted),
            ),
          );
        }
        final items = snapshot.data ?? const <Announcement>[];
        if (items.isEmpty) {
          return const EmptyState(
            icon: Icons.campaign_outlined,
            title: 'No announcements yet',
            message:
                'Barangay announcements will appear here as soon as they are published.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, i) => _AnnouncementCard(
            announcement: items[i],
            onTap: () => _openAnnouncement(context, items[i]),
          ),
        );
      },
    );
  }

  void _openAnnouncement(BuildContext context, Announcement item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (context, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 28),
          children: [
            StatusBadge(
              label: item.category.label,
              color: item.category.color,
              icon: item.category.icon,
            ),
            const SizedBox(height: 12),
            Text(
              item.title,
              style: const TextStyle(
                fontSize: 20,
                height: 1.25,
                fontWeight: FontWeight.w700,
                color: AppColors.darkGreen,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '${item.authorName ?? 'Barangay staff'} · '
              '${dateTimeLabel(item.publishAt ?? item.createdAt)}',
              style: const TextStyle(fontSize: 9, color: AppColors.inkMuted),
            ),
            if (item.image != null) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.memory(
                  _bytes(item.image!.dataUrl),
                  width: double.infinity,
                  fit: BoxFit.cover,
                ),
              ),
            ],
            const SizedBox(height: 14),
            Text(
              item.body,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.65,
                color: AppColors.textDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({required this.announcement, required this.onTap});

  final Announcement announcement;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return EcoCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusBadge(
                label: announcement.category.shortLabel,
                color: announcement.category.color,
                icon: announcement.category.icon,
                compact: true,
              ),
              const Spacer(),
              Text(
                timeAgo(announcement.publishAt ?? announcement.createdAt),
                style: const TextStyle(
                  fontSize: 8.5,
                  color: AppColors.inkMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (announcement.image != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: Image.memory(
                    _bytes(announcement.image!.dataUrl),
                    height: 62,
                    width: 62,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 11),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      announcement.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textDark,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      announcement.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9.5,
                        height: 1.45,
                        color: AppColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

class _EventsTab extends StatelessWidget {
  const _EventsTab({required this.service});

  final EventService service;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<CommunityEvent>>(
      stream: service.watchPublished(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingView(label: 'Loading events');
        }
        final items = snapshot.data ?? const <CommunityEvent>[];
        if (items.isEmpty) {
          return const EmptyState(
            icon: Icons.event_outlined,
            title: 'No events scheduled',
            message: 'Clean-up drives and collection days will show up here.',
          );
        }
        final upcoming = items.where((e) => !e.isCompleted).toList();
        final past = items.where((e) => e.isCompleted).toList();

        return ListView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
          children: [
            if (upcoming.isNotEmpty) ...[
              const _GroupLabel('UPCOMING & ONGOING'),
              const SizedBox(height: 8),
              for (final event in upcoming) ...[
                _EventCard(event: event),
                const SizedBox(height: 12),
              ],
            ],
            if (past.isNotEmpty) ...[
              const SizedBox(height: 6),
              const _GroupLabel('PAST EVENTS'),
              const SizedBox(height: 8),
              for (final event in past) ...[
                _EventCard(event: event, muted: true),
                const SizedBox(height: 12),
              ],
            ],
          ],
        );
      },
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 9,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.0,
        color: AppColors.inkMuted,
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({required this.event, this.muted = false});

  final CommunityEvent event;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final ongoing = !event.isCompleted && event.startAt.isBefore(now);
    return EcoCard(
      padding: const EdgeInsets.all(14),
      color: muted ? AppColors.cream : Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              StatusBadge(
                label: ongoing ? 'Happening now' : event.category.label,
                color: ongoing ? AppColors.warning : event.category.color,
                icon: ongoing ? Icons.bolt_rounded : event.category.icon,
                compact: true,
              ),
              const Spacer(),
              Text(
                dateLabel(event.startAt),
                style: const TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          Text(
            event.title,
            style: const TextStyle(
              fontSize: 13,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: AppColors.textDark,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            event.description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 9.5,
              height: 1.45,
              color: AppColors.inkMuted,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.place_outlined,
                size: 12,
                color: AppColors.primary,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  event.location,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 9,
                    color: AppColors.inkMuted,
                  ),
                ),
              ),
              const Icon(
                Icons.schedule_rounded,
                size: 12,
                color: AppColors.inkMuted,
              ),
              const SizedBox(width: 4),
              Text(
                timeLabel(event.startAt),
                style: const TextStyle(fontSize: 9, color: AppColors.inkMuted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Posts
// ---------------------------------------------------------------------------

class _PostsTab extends StatefulWidget {
  const _PostsTab({required this.service, required this.onCompose});

  final CommunityPostService service;
  final VoidCallback onCompose;

  @override
  State<_PostsTab> createState() => _PostsTabState();
}

class _PostsTabState extends State<_PostsTab> {
  int _page = 0;
  int _pageSize = 10;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    final service = widget.service;
    return StreamBuilder<List<CommunityPost>>(
      stream: service.watchFeed(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const LoadingView(label: 'Loading community posts');
        }
        if (snapshot.hasError) {
          return Center(
            child: Text(
              AppFeedback.describe(snapshot.error!),
              style: const TextStyle(fontSize: 10.5, color: AppColors.inkMuted),
            ),
          );
        }
        final posts = snapshot.data ?? const <CommunityPost>[];
        final page = clampPage(_page, posts.length, _pageSize);
        final visible = pageSlice(posts, page, _pageSize);
        return ListView(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
          children: [
            _ComposerBar(
              name: user?.firstName ?? 'there',
              onTap: widget.onCompose,
            ),
            const SizedBox(height: 14),
            if (posts.isEmpty)
              const EmptyState(
                icon: Icons.forum_outlined,
                title: 'No posts yet',
                message: 'Share a photo or a quick update with your neighbors.',
                compact: true,
              ),
            for (final post in visible) ...[
              _PostCard(
                post: post,
                currentUserId: user?.uid,
                onTap: () => context.push('/community-post/${post.id}'),
                onLike: () => _toggleLike(context, post),
              ),
              const SizedBox(height: 12),
            ],
            if (posts.isNotEmpty)
              EcoPaginationBar(
                page: page,
                pageSize: _pageSize,
                total: posts.length,
                onPageChanged: (next) => setState(() => _page = next),
                onPageSizeChanged: (size) => setState(() {
                  _pageSize = size;
                  _page = 0;
                }),
              ),
          ],
        );
      },
    );
  }

  Future<void> _toggleLike(BuildContext context, CommunityPost post) async {
    final user = context.read<AuthProvider>().currentUser;
    if (user == null) return;
    try {
      await widget.service.toggleLike(post: post, userId: user.uid);
    } catch (e) {
      if (context.mounted) {
        AppFeedback.error(context, AppFeedback.describe(e));
      }
    }
  }
}

class _ComposerBar extends StatelessWidget {
  const _ComposerBar({required this.name, required this.onTap});

  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return EcoCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            height: 32,
            width: 32,
            decoration: const BoxDecoration(
              color: AppColors.lightGreen,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.edit_outlined,
              size: 15,
              color: AppColors.forest,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Share something with your barangay, $name…',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5, color: AppColors.inkMuted),
            ),
          ),
        ],
      ),
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard({
    required this.post,
    required this.currentUserId,
    required this.onTap,
    required this.onLike,
  });

  final CommunityPost post;
  final String? currentUserId;
  final VoidCallback onTap;
  final VoidCallback onLike;

  @override
  Widget build(BuildContext context) {
    final initial = post.authorName.trim().isEmpty
        ? '?'
        : post.authorName.trim()[0].toUpperCase();
    return EcoCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                height: 34,
                width: 34,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: AppColors.lightGreen,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  initial,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.forest,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            post.authorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textDark,
                            ),
                          ),
                        ),
                        if (post.isStaffPost) ...[
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.mint,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: const Text(
                              'Barangay',
                              style: TextStyle(
                                fontSize: 7,
                                fontWeight: FontWeight.w700,
                                color: AppColors.forest,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      timeAgo(post.createdAt),
                      style: const TextStyle(
                        fontSize: 8.5,
                        color: AppColors.inkMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            post.body,
            maxLines: 6,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              height: 1.55,
              color: AppColors.textDark,
            ),
          ),
          if (post.image != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(
                _bytes(post.image!.dataUrl),
                width: double.infinity,
                height: 170,
                fit: BoxFit.cover,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              _PostAction(
                icon: post.likedByUser(currentUserId)
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                label: '${post.likeCount}',
                active: post.likedByUser(currentUserId),
                onTap: onLike,
              ),
              const SizedBox(width: 16),
              _PostAction(
                icon: Icons.mode_comment_outlined,
                label: '${post.commentCount}',
                onTap: onTap,
              ),
              const Spacer(),
              const Text(
                'Read more',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PostAction extends StatelessWidget {
  const _PostAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.error : AppColors.inkMuted;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 3),
        child: Row(
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PostDraft {
  const _PostDraft({required this.body, this.image});

  final String body;
  final UploadPayload? image;
}

class _ComposerSheet extends StatefulWidget {
  const _ComposerSheet();

  @override
  State<_ComposerSheet> createState() => _ComposerSheetState();
}

class _ComposerSheetState extends State<_ComposerSheet> {
  final _body = TextEditingController();
  UploadPayload? _image;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, viewInsets + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text(
                'New community post',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppColors.darkGreen,
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ],
          ),
          TextField(
            controller: _body,
            minLines: 4,
            maxLines: 8,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              hintText: 'What is happening in your barangay?',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          ImagePickerField(
            value: _image,
            label: 'Add a photo (optional)',
            helper: 'JPG, PNG or WebP',
            previewHeight: 120,
            onChanged: (value) => setState(() => _image = value),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 46,
            child: FilledButton(
              onPressed: () {
                final text = _body.text.trim();
                if (text.isEmpty) {
                  AppFeedback.error(context, 'Write something first.');
                  return;
                }
                Navigator.of(
                  context,
                ).pop(_PostDraft(body: text, image: _image));
              },
              child: const Text('Post to community'),
            ),
          ),
        ],
      ),
    );
  }
}

Uint8List _bytes(String dataUrl) {
  final comma = dataUrl.indexOf(',');
  if (comma < 0) return Uint8List(0);
  return base64Decode(dataUrl.substring(comma + 1));
}
