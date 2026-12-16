import 'package:flutter/material.dart';

/// A finite perspective animation. The painted child is cached, with no timer,
/// physics simulation, network asset, blur or repeating idle animation.
class DepthMotion extends StatefulWidget {
  final Widget child;
  const DepthMotion({super.key, required this.child});

  @override
  State<DepthMotion> createState() => _DepthMotionState();
}

class _DepthMotionState extends State<DepthMotion>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  Animation<Offset> _tilt = const AlwaysStoppedAnimation(Offset.zero);
  bool _started = false;
  bool _reduced = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 240));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    if (_reduced || !TickerMode.valuesOf(context).enabled) {
      _controller.stop();
      _tilt = const AlwaysStoppedAnimation(Offset.zero);
    } else if (!_started) {
      _started = true;
      _tilt = Tween(begin: const Offset(-.035, .025), end: Offset.zero).animate(
          CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
      _controller.forward(from: 0);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground) {
      _controller.stop();
      _tilt = const AlwaysStoppedAnimation(Offset.zero);
      if (mounted) setState(() {});
    }
  }

  void _move(Offset target) {
    if (_reduced || !_foreground || !TickerMode.valuesOf(context).enabled) return;
    setState(() {
      _tilt = Tween(begin: _tilt.value, end: target).animate(
          CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
      _controller.forward(from: 0);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
        // Listener observes taps without competing with buttons or vertical scroll.
        onPointerDown: (_) => _move(const Offset(.022, -.028)),
        onPointerUp: (_) => _move(Offset.zero),
        onPointerCancel: (_) => _move(Offset.zero),
        child: AnimatedBuilder(
          animation: _controller,
          child: RepaintBoundary(child: widget.child),
          builder: (context, child) => Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, .0008)
              ..rotateX(_tilt.value.dx)
              ..rotateY(_tilt.value.dy),
            child: child,
          ),
        ),
      );
}
