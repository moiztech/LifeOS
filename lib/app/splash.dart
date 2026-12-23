import 'package:material_ui/material_ui.dart';

import 'package:lifeos/core/theme/app_theme.dart';
import 'package:lifeos/core/widgets/glass.dart';

/// Shown while the app opens its local database. It continues the native
/// launch screen: the mark settles, its orb lights up and the name rises in.
class SplashView extends StatefulWidget {
  const SplashView({super.key});

  @override
  State<SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: AmbientBackground(
        child: Center(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = _controller.value;
              final settle = Curves.easeOutBack.transform(
                (t / 0.6).clamp(0.0, 1.0),
              );
              final glow = Curves.easeOut.transform(
                ((t - 0.3) / 0.5).clamp(0.0, 1.0),
              );
              final words = Curves.easeOutCubic.transform(
                ((t - 0.4) / 0.6).clamp(0.0, 1.0),
              );
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Transform.scale(
                    scale: 0.86 + 0.14 * settle,
                    child: LifeOSMark(size: 112, glow: glow),
                  ),
                  const SizedBox(height: 26),
                  Opacity(
                    opacity: words,
                    child: Transform.translate(
                      offset: Offset(0, 12 * (1 - words)),
                      child: Column(
                        children: [
                          Text(
                            'LifeOS',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontSize: 34,
                              letterSpacing: -1.4,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Your life, beautifully in order',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The standalone app shown before startup work finishes.
class BootSplashApp extends StatelessWidget {
  const BootSplashApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      home: const SplashView(),
    );
  }
}
