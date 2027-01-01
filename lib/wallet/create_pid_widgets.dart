import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vardhman_b2b/app/theme_variants.dart';
import 'package:vardhman_b2b/common/breakpoints.dart';
import 'package:vardhman_b2b/common/thread_loader.dart';
import 'package:vardhman_b2b/constants.dart';
import 'package:vardhman_b2b/wallet/wallet_dialogs.dart';

const _line = Color(0xFFE6E8EB);

/// [duration], or none when the system asks for reduced motion.
Duration pidMotion(BuildContext context, int milliseconds) =>
    MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : Duration(milliseconds: milliseconds);

/// Fades [child] in while it rises a little, [delay] ms after it is built.
class PidReveal extends StatelessWidget {
  const PidReveal({super.key, this.delay = 0, required this.child});

  final int delay;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final total = delay + 320;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: pidMotion(context, total),
      curve: Interval(delay / total, 1, curve: Curves.easeOutCubic),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

typedef PidStep = ({String title, String hint, IconData icon});

/// The steps of Create PID: a side panel on a wide dialog, a bar across the
/// top on a narrow one. Steps before [current] are ticked and, when [onTap]
/// is given, go back to that step.
class PidStepper extends StatelessWidget {
  const PidStepper({
    super.key,
    required this.steps,
    required this.current,
    required this.isVertical,
    this.onTap,
  });

  final List<PidStep> steps;

  /// [steps].length when all are done.
  final int current;

  final bool isVertical;

  final ValueChanged<int>? onTap;

  Widget _circle(BuildContext context, int index) {
    final isDone = index < current;
    final isCurrent = index == current;
    final primary = VardhmanColors.red;

    return AnimatedContainer(
      duration: pidMotion(context, 300),
      curve: Curves.easeOut,
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isDone
            ? VardhmanColors.green
            : isCurrent
                ? primary
                : Colors.white,
        border: Border.all(
          width: 1.5,
          color: isDone
              ? VardhmanColors.green
              : isCurrent
                  ? primary
                  : const Color(0xFFCBD0D6),
        ),
        boxShadow: [
          BoxShadow(
            color: primary.withValues(alpha: isCurrent ? .28 : 0),
            blurRadius: 10,
            spreadRadius: 1,
          ),
        ],
      ),
      child: AnimatedSwitcher(
        duration: pidMotion(context, 250),
        transitionBuilder: (child, animation) =>
            ScaleTransition(scale: animation, child: child),
        child: Icon(
          isDone ? Icons.check_rounded : steps[index].icon,
          key: ValueKey(isDone),
          size: 17,
          color: isDone || isCurrent ? Colors.white : const Color(0xFF7A828C),
        ),
      ),
    );
  }

  /// The line after step [index], filling up once the step is done.
  Widget _connector(BuildContext context, int index) {
    return TweenAnimationBuilder<double>(
      tween: Tween(end: index < current ? 1 : 0),
      duration: pidMotion(context, 400),
      curve: Curves.easeInOut,
      builder: (context, value, _) => DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(1),
          gradient: LinearGradient(
            begin: isVertical ? Alignment.topCenter : Alignment.centerLeft,
            end: isVertical ? Alignment.bottomCenter : Alignment.centerRight,
            stops: [value, value],
            colors: [VardhmanColors.green, const Color(0xFFD9DDE2)],
          ),
        ),
      ),
    );
  }

  Widget _tappable(int index, Widget child) {
    final canTap = onTap != null && index < current;

    return Semantics(
      button: canTap,
      selected: index == current,
      label: isVertical ? null : steps[index].title,
      child: InkWell(
        onTap: canTap ? () => onTap!(index) : null,
        borderRadius: BorderRadius.circular(18),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      isVertical ? _vertical(context) : _horizontal(context);

  Widget _vertical(BuildContext context) {
    return Container(
      width: 232,
      padding: const EdgeInsets.fromLTRB(22, 26, 16, 20),
      decoration: const BoxDecoration(
        color: Color(0xFFF7F8FA),
        border: Border(right: BorderSide(color: _line)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (final (index, step) in steps.indexed) ...[
              _tappable(
                index,
                Row(
                  spacing: 12,
                  children: <Widget>[
                    _circle(context, index),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          AnimatedDefaultTextStyle(
                            duration: pidMotion(context, 250),
                            style: DefaultTextStyle.of(context).style.copyWith(
                                  fontSize: 14,
                                  fontWeight: index == current
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: index > current
                                      ? const Color(0xFF6B7280)
                                      : VardhmanColors.darkGrey,
                                ),
                            child: Text(step.title),
                          ),
                          Text(
                            step.hint,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF6B7280),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (index < steps.length - 1)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 5, 0, 5),
                    child: SizedBox(
                      width: 2,
                      height: 30,
                      child: _connector(context, index),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _horizontal(BuildContext context) {
    final shown = current.clamp(0, steps.length - 1);

    return Container(
      padding: const EdgeInsets.fromLTRB(9, 4, 9, 8),
      decoration: const BoxDecoration(
        color: Color(0xFFF7F8FA),
        border: Border(bottom: BorderSide(color: _line)),
      ),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              for (final index in steps.indexed.map((step) => step.$1)) ...[
                _tappable(
                  index,
                  // 48 px to tap, whatever the circle's size.
                  Padding(
                    padding: const EdgeInsets.all(7),
                    child: _circle(context, index),
                  ),
                ),
                if (index < steps.length - 1)
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.zero,
                      child: SizedBox(
                        height: 2,
                        child: _connector(context, index),
                      ),
                    ),
                  ),
              ],
            ],
          ),
          Text(
            current < steps.length
                ? 'Step ${shown + 1} of ${steps.length} · ${steps[shown].title}'
                : 'All steps done',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: VardhmanColors.darkGrey,
            ),
          ),
        ],
      ),
    );
  }
}

/// A group of fields or facts under a heading, with an optional [onEdit].
class PidCard extends StatelessWidget {
  const PidCard({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.onEdit,
  });

  final IconData icon;

  final String title;

  final VoidCallback? onEdit;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isCompact = context.isCompact;

    // 48 px to tap on a phone.
    final headerHeight = isCompact && onEdit != null ? 48.0 : 28.0;

    return Container(
      padding: EdgeInsets.all(isCompact ? 14 : 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: <Widget>[
          SizedBox(
            height: headerHeight,
            child: Row(
              spacing: 8,
              children: <Widget>[
                Icon(icon, size: 18, color: VardhmanColors.red),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (onEdit != null)
                  TextButton.icon(
                    onPressed: onEdit,
                    style: TextButton.styleFrom(
                      foregroundColor: VardhmanColors.red,
                      minimumSize: Size(0, headerHeight),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 15),
                    label: const Text('Edit'),
                  ),
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// A tinted line with an icon: a hint, a warning or an error.
class PidNote extends StatelessWidget {
  const PidNote({
    super.key,
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;

  final String text;

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: .25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: <Widget>[
          Icon(icon, size: 18, color: color),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }
}

/// The customer JDE confirmed, under the search.
class PidCustomerCard extends StatelessWidget {
  const PidCustomerCard({
    super.key,
    required this.name,
    required this.code,
    required this.details,
  });

  final String name;

  final String code;

  /// Icon and text of each thing JDE has about the customer.
  final List<(IconData, String)> details;

  @override
  Widget build(BuildContext context) {
    final green = VardhmanColors.green;

    final initials = name
        .split(RegExp(r'[^a-zA-Z0-9]+'))
        .where((word) => word.isNotEmpty)
        .take(2)
        .map((word) => word[0].toUpperCase())
        .join();

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: green.withValues(alpha: .05),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: green.withValues(alpha: .35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 14,
        children: <Widget>[
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: ThemeVariants.current.primaryFill(),
            ),
            child: Text(
              initials,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  name.isEmpty ? 'Name not available' : name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text('User Code $code',
                        style: const TextStyle(fontSize: 12.5)),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: <Widget>[
                        Icon(Icons.verified, size: 15, color: green),
                        const Text(
                          'Verified in JDE',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (details.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  for (final (icon, text) in details)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: <Widget>[
                          Icon(icon, size: 16, color: const Color(0xFF6B7280)),
                          Expanded(
                            child: Text(
                              text,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// While the PID is made: the bank, then JDE, each ticked when done.
class PidProgressView extends StatelessWidget {
  const PidProgressView({super.key, required this.isSaving});

  /// The bank made the PID; JDE is saving it.
  final bool isSaving;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            spacing: 24,
            children: <Widget>[
              const ThreadLoader(),
              Semantics(
                liveRegion: true,
                child: AnimatedSwitcher(
                  duration: pidMotion(context, 300),
                  child: Text(
                    isSaving
                        ? 'Saving the PID in JDE...'
                        : 'Creating the PID with the bank...',
                    key: ValueKey(isSaving),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              Column(
                spacing: 10,
                children: <Widget>[
                  _stage(
                    context,
                    Icons.account_balance_outlined,
                    'Register with the bank',
                    isActive: !isSaving,
                    isDone: isSaving,
                  ),
                  _stage(
                    context,
                    Icons.storage_outlined,
                    'Save in JDE',
                    isActive: isSaving,
                    isDone: false,
                  ),
                ],
              ),
              const Text(
                'Please do not close or refresh this page.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: Color(0xFF6B7280)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stage(
    BuildContext context,
    IconData icon,
    String text, {
    required bool isActive,
    required bool isDone,
  }) {
    final color = isDone
        ? VardhmanColors.green
        : isActive
            ? VardhmanColors.red
            : const Color(0xFF9AA1AA);

    return AnimatedContainer(
      duration: pidMotion(context, 300),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isActive || isDone ? .06 : 0),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isActive || isDone ? color.withValues(alpha: .35) : _line,
        ),
      ),
      child: Row(
        spacing: 12,
        children: <Widget>[
          Icon(icon, size: 20, color: color),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          SizedBox.square(
            dimension: 18,
            child: isDone
                ? Icon(Icons.check_circle, size: 18, color: color)
                : isActive
                    ? CircularProgressIndicator(strokeWidth: 2, color: color)
                    : null,
          ),
        ],
      ),
    );
  }
}

/// How creating a PID ended.
class PidOutcome {
  const PidOutcome({
    required this.kind,
    required this.title,
    required this.message,
    this.pid,
    this.facts = const {},
  });

  final WalletResultKind kind;

  final String title;

  final String message;

  final String? pid;

  final Map<String, String> facts;
}

class PidOutcomeView extends StatelessWidget {
  const PidOutcomeView(this.outcome, {super.key});

  final PidOutcome outcome;

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (outcome.kind) {
      WalletResultKind.success => (VardhmanColors.green, Icons.check_rounded),
      WalletResultKind.pending => (
          Colors.orange.shade800,
          Icons.priority_high_rounded
        ),
      WalletResultKind.unknown => (
          Colors.orange.shade800,
          Icons.question_mark_rounded
        ),
      WalletResultKind.failed => (VardhmanColors.error, Icons.close_rounded),
    };

    final pid = outcome.pid;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Center(child: _badge(context, color, icon)),
              const SizedBox(height: 16),
              PidReveal(
                delay: 150,
                child: Semantics(
                  liveRegion: true,
                  child: Column(
                    spacing: 6,
                    children: <Widget>[
                      Text(
                        outcome.title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        outcome.message,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          height: 1.4,
                          color: Color(0xFF555D67),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (pid != null) ...[
                const SizedBox(height: 20),
                PidReveal(delay: 250, child: _PidNumber(pid)),
              ],
              if (outcome.facts.isNotEmpty) ...[
                const SizedBox(height: 16),
                PidReveal(delay: 350, child: PidFacts(outcome.facts)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _badge(BuildContext context, Color color, IconData icon) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: pidMotion(context, 550),
      curve: Curves.easeOutBack,
      builder: (context, value, child) =>
          Transform.scale(scale: value, child: child),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color.withValues(alpha: .12),
        ),
        child: CircleAvatar(
          radius: 28,
          backgroundColor: color,
          child: Icon(icon, size: 34, color: Colors.white),
        ),
      ),
    );
  }
}

/// The new PID, large, with a copy button.
class _PidNumber extends StatefulWidget {
  const _PidNumber(this.pid);

  final String pid;

  @override
  State<_PidNumber> createState() => _PidNumberState();
}

class _PidNumberState extends State<_PidNumber> {
  bool _copied = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.pid));

    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final primary = VardhmanColors.red;

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 12, 10, 12),
      decoration: BoxDecoration(
        color: primary.withValues(alpha: .06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: primary.withValues(alpha: .25)),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: <Widget>[
                const Text(
                  'PID',
                  style: TextStyle(fontSize: 12, color: Color(0xFF555D67)),
                ),
                SelectableText(
                  widget.pid,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: .5,
                  ),
                ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: _copy,
            style: TextButton.styleFrom(foregroundColor: primary),
            icon: Icon(_copied ? Icons.check : Icons.copy_rounded, size: 16),
            label: Text(_copied ? 'Copied' : 'Copy'),
          ),
        ],
      ),
    );
  }
}

/// Label / value lines; an empty value shows as a dash.
class PidFacts extends StatelessWidget {
  const PidFacts(this.facts, {super.key});

  final Map<String, String> facts;

  @override
  Widget build(BuildContext context) {
    return Column(
      spacing: 9,
      children: <Widget>[
        for (final fact in facts.entries)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              SizedBox(
                width: 112,
                child: Text(
                  fact.key,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF6B7280),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  fact.value.isEmpty ? '—' : fact.value,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
