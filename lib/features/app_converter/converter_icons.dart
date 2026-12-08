import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// app-converter/converterIcons.jsx: tab icons for converted apps. The names
/// are the ones backend's preview script and the built app understand
/// (`app.icons`); the web copies their Lucide paths, here they are the same
/// Lucide icons. An unknown name draws the grid.
const converterIcons = <String, IconData>{
  'home': LucideIcons.house,
  'search': LucideIcons.search,
  'user': LucideIcons.user,
  'shopping-bag': LucideIcons.shoppingBag,
  'shopping-cart': LucideIcons.shoppingCart,
  'heart': LucideIcons.heart,
  'bell': LucideIcons.bell,
  'mail': LucideIcons.mail,
  'phone': LucideIcons.phone,
  'map-pin': LucideIcons.mapPin,
  'calendar': LucideIcons.calendar,
  'calendar-check': LucideIcons.calendarCheck,
  'newspaper': LucideIcons.newspaper,
  'book-open': LucideIcons.bookOpen,
  'graduation-cap': LucideIcons.graduationCap,
  'briefcase': LucideIcons.briefcase,
  'tag': LucideIcons.tag,
  'info': LucideIcons.info,
  'help-circle': LucideIcons.circleQuestionMark,
  'message-circle': LucideIcons.messageCircle,
  'image': LucideIcons.image,
  'play-circle': LucideIcons.circlePlay,
  'music': LucideIcons.music,
  'utensils': LucideIcons.utensils,
  'coffee': LucideIcons.coffee,
  'star': LucideIcons.star,
  'grid': LucideIcons.layoutGrid,
  'list': LucideIcons.list,
  'settings': LucideIcons.settings,
  'menu': LucideIcons.menu,
  'building': LucideIcons.building,
  'car': LucideIcons.car,
  'dumbbell': LucideIcons.dumbbell,
  'gift': LucideIcons.gift,
  'globe': LucideIcons.globe,
  'layers': LucideIcons.layers,
  'store': LucideIcons.store,
  'users': LucideIcons.users,
};

/// CONVERTER_ICON_NAMES.
final converterIconNames = converterIcons.keys.toList(growable: false);

/// ConverterTabIcon.
class ConverterTabIcon extends StatelessWidget {
  const ConverterTabIcon({super.key, required this.name, this.size = 20, this.color});

  final String? name;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) => Icon(converterIcons[name] ?? converterIcons['grid'], size: size, color: color);
}
