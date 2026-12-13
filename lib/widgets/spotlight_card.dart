import 'package:material_ui/material_ui.dart';

import '../models/watchlist_entry.dart';
import '../theme/app_colors.dart';
import 'poster.dart';

class SpotlightCard extends StatelessWidget {
  const SpotlightCard({super.key, required this.title, required this.onTap});

  final WatchlistEntry title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 136,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: PosterImage(
                        url: title.posterUrl ?? '',
                        title: title.title,
                        base64Data: title.posterBase64,
                      ),
                    ),
                  ),
                  Positioned(
                    top: 9,
                    left: 9,
                    child: PosterTag(
                      label: title.status == 'Want to Watch'
                          ? 'Upcoming'
                          : title.mediaType,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 9),
            Text(
              title.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${title.releaseDate?.year ?? 'Unknown'} · ${title.status}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: AppColors.textMuted, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
