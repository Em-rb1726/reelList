import 'package:material_ui/material_ui.dart';

import '../models/watchlist_entry.dart';
import '../theme/app_colors.dart';
import 'poster.dart';

class WatchlistEntryCard extends StatelessWidget {
  const WatchlistEntryCard({
    super.key,
    required this.title,
    required this.onTap,
  });

  final WatchlistEntry title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: SizedBox(
                  width: 84,
                  height: 118,
                  child: PosterImage(
                    url: title.posterUrl ?? '',
                    title: title.title,
                    base64Data: title.posterBase64,
                  ),
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: SizedBox(
                  height: 118,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          PosterTag(label: title.mediaType),
                          const Spacer(),
                        ],
                      ),
                      const SizedBox(height: 9),
                      Text(
                        title.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${title.releaseDate?.year ?? 'Unknown'} · ${title.status}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 11,
                        ),
                      ),
                      const Spacer(),
                      Row(
                        children: [
                          Icon(
                            title.status == 'Want to Watch'
                                ? Icons.bookmark_border
                                : title.status == 'Streaming'
                                ? Icons.play_circle_outline
                                : Icons.inventory_2_outlined,
                            color: AppColors.accent,
                            size: 15,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            title.status,
                            style: const TextStyle(
                              color: AppColors.accent,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Spacer(),
                          const Text(
                            'Details',
                            style: TextStyle(
                              color: AppColors.textMuted,
                              fontSize: 11,
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right,
                            size: 17,
                            color: AppColors.textMuted,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
