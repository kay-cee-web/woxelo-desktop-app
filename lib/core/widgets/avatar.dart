import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// ui/Avatar.jsx: a primary-600 circle with initials, or the profile picture.
enum AvatarSize {
  xs(28, 10),
  sm(32, 12),
  md(40, 14),
  lg(48, 16);

  const AvatarSize(this.diameter, this.fontSize);
  final double diameter;
  final double fontSize;
}

class Avatar extends StatelessWidget {
  const Avatar({super.key, this.name, this.email, this.imageUrl, this.size = AvatarSize.md, this.shadow = false});

  final String? name;
  final String? email;
  final String? imageUrl;
  final AvatarSize size;
  final bool shadow;

  /// initialsFrom() in Avatar.jsx: two words → two letters, one word → one,
  /// else the email's first letter, else "U".
  static String initialsFrom(String? name, String? email) {
    final words = (name ?? '').trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.length >= 2) return (words[0][0] + words[1][0]).toUpperCase();
    if (words.length == 1) return words[0][0].toUpperCase();
    final address = (email ?? '').trim();
    return address.isNotEmpty ? address[0].toUpperCase() : 'U';
  }

  @override
  Widget build(BuildContext context) {
    final d = size.diameter;
    final initials = Container(
      width: d,
      height: d,
      alignment: Alignment.center,
      color: AppColors.primary,
      child: Text(
        initialsFrom(name, email),
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: size.fontSize),
      ),
    );
    final url = imageUrl;
    return Container(
      width: d,
      height: d,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: shadow ? const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))] : null,
      ),
      child: ClipOval(
        child: url == null || url.isEmpty
            ? initials
            : CachedNetworkImage(
                imageUrl: url,
                width: d,
                height: d,
                fit: BoxFit.cover,
                placeholder: (_, _) => initials,
                errorWidget: (_, _, _) => initials,
              ),
      ),
    );
  }
}
