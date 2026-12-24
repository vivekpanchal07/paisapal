import 'package:material_ui/material_ui.dart';

import '../../core/widgets/coming_soon.dart';

/// The Split tab: friends and groups (design/screens/5-friends-groups.png).
class FriendsScreen extends StatelessWidget {
  const FriendsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const ComingSoon(title: 'Friends and groups', step: 5);
  }
}
