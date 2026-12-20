import 'package:material_ui/material_ui.dart';
import 'package:smolflock/smolflock.dart';

import 'flock_bird.dart';
import 'widgets.dart';

/// The picture and the name for an ability such as `math`.
({IconData icon, String name}) lookOf(String ability) => switch (ability) {
  'math' => (icon: Icons.calculate_rounded, name: 'Math'),
  'code' => (icon: Icons.code_rounded, name: 'Code'),
  'translate' => (icon: Icons.translate_rounded, name: 'Translation'),
  generalAbility => (icon: Icons.notes_rounded, name: 'Writing'),
  _ => (
    icon: Icons.auto_awesome_rounded,
    name: ability[0].toUpperCase() + ability.substring(1).replaceAll('-', ' '),
  ),
};

/// What people care about. How well a device can plan is our business.
Iterable<String> shownAbilities(Iterable<Expert> experts) => {
  for (final expert in experts)
    for (final ability in expert.abilities.keys)
      if (ability != generalAbility && ability != planAbility) ability,
};

/// The device of [workers] with the best expert for [ability], or null.
Worker? bestAt(String ability, List<Worker> workers) {
  final best = suited(ability, workers).firstOrNull;
  return best != null && best.can(ability) ? best : null;
}

/// Who in the flock is the best at what, and what is still missing.
class FlockAbilities extends StatelessWidget {
  const FlockAbilities({
    super.key,
    required this.team,
    required this.onMissing,
  });

  final List<Worker> team;

  /// The user wants an expert that nobody has.
  final VoidCallback onMissing;

  @override
  Widget build(BuildContext context) {
    final abilities = {
      'math',
      'code',
      'translate',
      ...shownAbilities(team.expand((w) => w.experts)),
    };
    return BrandCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(18, 16, 18, 6),
            child: Text(
              'The best in your flock at',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          for (final ability in abilities) _row(ability),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _row(String ability) {
    final look = lookOf(ability);
    final best = bestAt(ability, team);
    return InkWell(
      onTap: best == null ? onMissing : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        child: Row(
          children: [
            Icon(
              look.icon,
              size: 20,
              color: best == null ? Brand.mist : Brand.sky,
            ),
            const SizedBox(width: 14),
            Text(look.name),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                best?.name ?? 'Add an expert',
                textAlign: TextAlign.end,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: best == null ? Brand.sun : Brand.mist),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
