import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/routes.dart';
import '../../state/providers.dart';
import '../../widgets/community_widgets.dart';
import '../../widgets/primitives.dart';
import '../../widgets/states.dart';

class FollowsScreen extends ConsumerWidget {
  const FollowsScreen({super.key, required this.username, required this.followers});
  final String username;
  final bool followers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileByUsernameProvider(username));
    return Scaffold(
      appBar: AppBar(leading: const BackOrHome(), title: Text(followers ? 'Followers' : 'Following')),
      body: profile.when(
        loading: () => const ListSkeleton(count: 6, height: 56),
        error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(profileByUsernameProvider(username))),
        data: (p) => ref.watch(followListProvider((userId: p.id, followers: followers))).when(
              loading: () => const ListSkeleton(count: 6, height: 56),
              error: (e, _) => ErrorState(error: e, onRetry: () => ref.invalidate(followListProvider((userId: p.id, followers: followers)))),
              data: (list) => list.isEmpty
                  ? EmptyState(
                      glyph: '人',
                      title: followers ? 'No followers yet' : 'Not following anyone',
                      message: followers ? 'When readers follow ${p.name}, they appear here.' : '${p.name} hasn\'t followed anyone yet.',
                    )
                  : MaxWidth(
                      max: 720,
                      child: ListView.builder(
                        itemCount: list.length,
                        itemBuilder: (_, i) => ListTile(
                          leading: Avatar(profile: list[i]),
                          title: Text(list[i].name),
                          subtitle: Text('@${list[i].username}'),
                          onTap: () => Routes.user(context, list[i].username),
                        ),
                      ),
                    ),
            ),
      ),
    );
  }
}
