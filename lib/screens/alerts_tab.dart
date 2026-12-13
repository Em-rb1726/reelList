import 'package:material_ui/material_ui.dart';

import '../data/sample_watchlist.dart';
import '../models/watchlist_entry.dart';
import '../theme/app_colors.dart';
import '../widgets/poster.dart';
import '../widgets/section_heading.dart';

class AlertsTab extends StatelessWidget {
  const AlertsTab({super.key, required this.onOpenDetails});

  final ValueChanged<WatchlistEntry> onOpenDetails;

  @override
  Widget build(BuildContext context) {
    final alerts = [sampleWatchlist[1], sampleWatchlist[2], sampleWatchlist[3]];
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
          sliver: SliverList(
            delegate: SliverChildListDelegate([
              Row(
                children: [
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Release Alerts',
                          style: TextStyle(
                            color: AppColors.textPrimary,
                            fontSize: 25,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        SizedBox(height: 5),
                        Text(
                          'Reminders for your saved titles',
                          style: TextStyle(color: AppColors.textMuted),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () {},
                    child: const Text(
                      'Mark all read',
                      style: TextStyle(color: AppColors.accent, fontSize: 12),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 23),
              const SectionHeading(title: 'All Reminders'),
              const SizedBox(height: 12),
              for (final title in alerts) ...[
                _AlertCard(title: title, onTap: () => onOpenDetails(title)),
                const SizedBox(height: 12),
              ],
            ]),
          ),
        ),
      ],
    );
  }
}

class _AlertCard extends StatelessWidget {
  const _AlertCard({required this.title, required this.onTap});

  final WatchlistEntry title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = switch (title.title) {
      'Mickey 17' => 'Releases in theaters worldwide today',
      'Severance: S2' => 'Season premiere now streaming on Apple TV+',
      _ => 'Special 4K UHD release available',
    };
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(
                  width: 70,
                  height: 96,
                  child: PosterImage(
                    url: title.posterUrl ?? '',
                    title: title.title,
                    base64Data: title.posterBase64,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PosterTag(label: title.mediaType.toUpperCase()),
                    const SizedBox(height: 8),
                    Text(
                      title.title,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: AppColors.textMuted,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        const Icon(
                          Icons.schedule,
                          color: AppColors.accent,
                          size: 14,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          title.title == 'Mickey 17'
                              ? 'Upcoming · Apr 18'
                              : 'Release reminder',
                          style: const TextStyle(
                            color: AppColors.accent,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
