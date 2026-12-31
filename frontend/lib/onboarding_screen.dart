import 'package:flutter/material.dart';
import 'db/local_db.dart';
import 'design.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key, this.desktop = false});
  final bool desktop;
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;
  static const _steps = [
    (
      Icons.assignment_outlined,
      'Oral lesion screening',
      'Start a new case with the patient ID. For a returning patient, check the previous findings before you continue.',
    ),
    (
      Icons.add_a_photo_outlined,
      'Record the findings',
      'Enter the patient history, lesion site and examination findings. Confirm consent before taking or uploading a clear photo.',
    ),
    (
      Icons.fact_check_outlined,
      'Review the assessment',
      'Compare the clinical and image scores. Review the risk factors and recommendations alongside your clinical findings.',
    ),
  ];

  Future<void> _finish() async {
    await LocalDb.instance.markOnboardingDone();
    if (mounted) Navigator.pushReplacementNamed(context, '/login');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _go(int index) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(index);
    } else {
      _controller.animateToPage(
        index,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final split =
        widget.desktop &&
        MediaQuery.sizeOf(context).width >= 960 &&
        MediaQuery.sizeOf(context).height > 480;
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            if (split) Expanded(child: BrandPanel(step: _page)),
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 540),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            if (!split)
                              Expanded(
                                child: Text(
                                  'Saveetha Oral Sentry',
                                  style: TextStyle(
                                    color: palette.brand,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 17,
                                  ),
                                ),
                              )
                            else
                              const Spacer(),
                            TextButton(
                              onPressed: _finish,
                              child: const Text('Skip'),
                            ),
                          ],
                        ),
                        Expanded(
                          child: PageView.builder(
                            controller: _controller,
                            itemCount: _steps.length,
                            onPageChanged: (value) =>
                                setState(() => _page = value),
                            itemBuilder: (context, index) {
                              final step = _steps[index];
                              return Center(
                                child: SingleChildScrollView(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (!split) ...[
                                        Container(
                                          width: double.infinity,
                                          height:
                                              MediaQuery.sizeOf(
                                                    context,
                                                  ).height <
                                                  680
                                              ? 136
                                              : 202,
                                          decoration: palette.cover.copyWith(
                                            borderRadius: Sentry.panelRadius,
                                            boxShadow: palette.lift,
                                          ),
                                          child: Center(
                                            child: EnamelStudy(
                                              size: 196,
                                              step: index,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 24),
                                      ],
                                      Row(
                                        children: [
                                          Icon(
                                            step.$1,
                                            color: palette.brand,
                                            size: 24,
                                          ),
                                          const SizedBox(width: 12),
                                          for (
                                            int i = 0;
                                            i < _steps.length;
                                            i++
                                          )
                                            Container(
                                              height: 5,
                                              width: i == index ? 38 : 14,
                                              margin: const EdgeInsets.only(
                                                right: 5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: i == index
                                                    ? palette.brand
                                                    : palette.line,
                                                borderRadius: Sentry.radius,
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 24),
                                      Semantics(
                                        header: true,
                                        liveRegion: true,
                                        child: Text(
                                          step.$2,
                                          style: const TextStyle(
                                            fontSize: 30,
                                            height: 1.15,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                      Text(
                                        step.$3,
                                        style: TextStyle(
                                          fontSize: 17,
                                          height: 1.5,
                                          color: palette.secondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 16,
                          children: [
                            if (_page > 0)
                              IconButton(
                                tooltip: 'Previous step',
                                onPressed: () => _go(_page - 1),
                                icon: const Icon(Icons.arrow_back),
                              ),
                            Text('${_page + 1} of ${_steps.length}'),
                            FilledButton(
                              onPressed: _page == _steps.length - 1
                                  ? _finish
                                  : () => _go(_page + 1),
                              child: Text(
                                _page == _steps.length - 1 ? 'Sign in' : 'Next',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
