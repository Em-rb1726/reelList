import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';

class PosterTag extends StatelessWidget {
  const PosterTag({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        child: Text(
          label,
          style: const TextStyle(
            color: AppColors.accent,
            fontSize: 9,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class PosterImage extends StatelessWidget {
  const PosterImage({
    super.key,
    required this.url,
    required this.title,
    this.base64Data,
  });

  final String url;
  final String title;
  final String? base64Data;

  @override
  Widget build(BuildContext context) {
    if (base64Data?.isNotEmpty ?? false) {
      try {
        return Image.memory(
          base64Decode(base64Data!),
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => _urlImage(),
        );
      } on FormatException {
        return _urlImage();
      }
    }
    return _urlImage();
  }

  Widget _urlImage() {
    if (url.isEmpty) {
      return const PosterFallback(icon: Icons.local_movies_outlined);
    }
    return Image.network(
      url,
      fit: BoxFit.cover,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return const PosterFallback(icon: Icons.local_movies_outlined);
      },
      errorBuilder: (context, error, stackTrace) =>
          const PosterFallback(icon: Icons.local_movies_outlined),
    );
  }
}

class PosterFallback extends StatelessWidget {
  const PosterFallback({super.key, required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surfaceRaised,
      alignment: Alignment.center,
      child: Icon(
        icon,
        color: AppColors.accent.withValues(alpha: 0.8),
        size: 32,
      ),
    );
  }
}
