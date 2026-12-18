import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../services/naseh_ai_service.dart';
import '../widgets/animated_widgets.dart';
import '../widgets/naseh_message.dart';

class ChatMessage {
  final String text;
  final bool isUser;
  final bool isError;
  ChatMessage(this.text, this.isUser, {this.isError = false});
}

const nasehBusyMessage = 'عفواً.. ناصح مشغول شوية دلوقتي، جرّب تبعت رسالتك تاني كمان ثواني.';

/// History sent to the model: real turns only (no greeting, no error bubbles).
List<NasehTurn> nasehHistory() => AIAdvisorScreen.messages
    .where((m) => !m.isError)
    .skip(1)
    .map((m) => NasehTurn(m.text, m.isUser))
    .toList();

class AIAdvisorScreen extends StatefulWidget {
  const AIAdvisorScreen({super.key});

  // Static so messages persist across navigation and are shared with the floating chat.
  static final List<ChatMessage> messages = [];

  @override
  State<AIAdvisorScreen> createState() => _AIAdvisorScreenState();
}

class _AIAdvisorScreenState extends State<AIAdvisorScreen> {
  final TextEditingController _msgCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  List<ChatMessage> get _messages => AIAdvisorScreen.messages;
  bool _isLoading = false;

  static const _suggestions = [
    'حلّل وضعي المالي',
    'صرفت كام الشهر ده؟',
    'مين عليه فلوس ليا؟',
    'أشتري إيه الأول؟',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final greeting = context.t('naseh_greeting');
    if (AIAdvisorScreen.messages.isEmpty) {
      AIAdvisorScreen.messages.add(ChatMessage(greeting, false));
    } else if (AIAdvisorScreen.messages.length == 1 && !AIAdvisorScreen.messages[0].isUser) {
      AIAdvisorScreen.messages[0] = ChatMessage(greeting, false);
    }
  }

  @override
  void dispose() {
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    for (final delay in const [Duration.zero, Duration(milliseconds: 150)]) {
      Future.delayed(delay, () {
        if (_scrollCtrl.hasClients) {
          _scrollCtrl.animateTo(_scrollCtrl.position.maxScrollExtent,
              duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        }
      });
    }
  }

  Future<void> _sendMessage({String? retryText}) async {
    final text = retryText ?? _msgCtrl.text.trim();
    if (text.isEmpty || _isLoading) return;

    setState(() {
      if (retryText != null) {
        if (_messages.isNotEmpty && _messages.last.isError) _messages.removeLast();
      } else {
        _messages.add(ChatMessage(text, true));
      }
      while (_messages.length > 9) {
        _messages.removeAt(1);
      }
      _isLoading = true;
      if (retryText == null) _msgCtrl.clear();
    });
    _scrollToBottom();

    final budget = Provider.of<BudgetProvider>(context, listen: false);
    try {
      final answer = await NasehAiService.ask(budget, text, history: nasehHistory());
      _messages.add(ChatMessage(answer, false));
    } catch (e) {
      debugPrint('Naseh error: $e');
      _messages.add(ChatMessage(nasehBusyMessage, false, isError: true));
    }
    if (mounted) setState(() => _isLoading = false);
    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 800;
    final showSuggestions = _messages.where((m) => m.isUser).isEmpty && !_isLoading;
    return Padding(
      padding: EdgeInsets.all(isMobile ? 12.0 : 32.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(radius: 18, backgroundImage: AssetImage('assets/naseh_avatar.png')),
              const SizedBox(width: 12),
              Text(context.t('Naseh'), style: TextStyle(fontSize: isMobile ? 20 : 26, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 20),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: kSurfaceColor,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white.withOpacity(0.05)),
              ),
              child: Column(
                children: [
                  Expanded(
                    child: ListView.builder(
                      controller: _scrollCtrl,
                      padding: EdgeInsets.all(isMobile ? 14 : 22),
                      itemCount: _messages.length + (_isLoading ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index == _messages.length) return const _TypingBubble();
                        return AnimatedEntry(
                          key: ObjectKey(_messages[index]),
                          duration: const Duration(milliseconds: 300),
                          child: _buildChatBubble(_messages[index], index, isMobile),
                        );
                      },
                    ),
                  ),
                  if (showSuggestions)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final s in _suggestions)
                            ActionChip(
                              label: Text(s),
                              labelStyle: const TextStyle(color: kPrimaryColor, fontSize: 13, fontWeight: FontWeight.w600),
                              backgroundColor: kPrimaryColor.withOpacity(0.08),
                              side: BorderSide(color: kPrimaryColor.withOpacity(0.25)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                              onPressed: () {
                                _msgCtrl.text = s;
                                _sendMessage();
                              },
                            ),
                        ],
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: kBgColor,
                      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18)),
                      border: Border.all(color: kSurfaceColor, width: 2),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _msgCtrl,
                            maxLines: 5,
                            minLines: 1,
                            keyboardType: TextInputType.multiline,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _sendMessage(),
                            style: const TextStyle(color: Colors.white, fontSize: 15),
                            decoration: InputDecoration(
                              hintText: context.t('Ask the AI Advisor...'),
                              hintStyle: const TextStyle(color: Colors.white38),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(vertical: 10),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        AnimatedButton(
                          onPressed: _isLoading ? null : _sendMessage,
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _isLoading ? kPrimaryColor.withOpacity(0.5) : kPrimaryColor,
                            ),
                            child: IconButton(
                              icon: const Icon(Icons.arrow_upward_rounded, color: Colors.black),
                              onPressed: _isLoading ? null : _sendMessage,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatBubble(ChatMessage msg, int index, bool isMobile) {
    final isUser = msg.isUser;
    final maxWidth = MediaQuery.of(context).size.width * (isMobile ? 0.85 : 0.6);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!isUser) ...[
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: CircleAvatar(radius: 16, backgroundImage: AssetImage('assets/naseh_avatar.png')),
            ),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: Column(
                crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: isUser ? kPrimaryColor.withOpacity(0.92) : Colors.white.withOpacity(0.05),
                      borderRadius: BorderRadiusDirectional.only(
                        topStart: const Radius.circular(18),
                        topEnd: const Radius.circular(18),
                        bottomStart: Radius.circular(isUser ? 18 : 4),
                        bottomEnd: Radius.circular(isUser ? 4 : 18),
                      ),
                      border: msg.isError
                          ? Border.all(color: Colors.redAccent.withOpacity(0.5))
                          : (isUser ? null : Border.all(color: Colors.white.withOpacity(0.06))),
                    ),
                    child: isUser
                        ? SelectableText(
                            msg.text,
                            textDirection: nasehIsArabic(msg.text) ? TextDirection.rtl : TextDirection.ltr,
                            style: const TextStyle(color: Colors.black, fontSize: 15, fontWeight: FontWeight.w500),
                          )
                        : NasehMessage(
                            text: msg.text,
                            color: msg.isError ? Colors.redAccent.shade100 : Colors.white,
                            fontSize: 15,
                          ),
                  ),
                  if (msg.isError)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: TextButton.icon(
                        onPressed: () {
                          final prev = index > 0 ? _messages[index - 1] : null;
                          if (prev != null && prev.isUser) _sendMessage(retryText: prev.text);
                        },
                        icon: const Icon(Icons.refresh_rounded, size: 18, color: kPrimaryColor),
                        label: Text(context.t('Retry'),
                            style: const TextStyle(color: kPrimaryColor, fontWeight: FontWeight.bold)),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          backgroundColor: Colors.white.withOpacity(0.05),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TypingBubble extends StatefulWidget {
  const _TypingBubble();

  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          const CircleAvatar(radius: 16, backgroundImage: AssetImage('assets/naseh_avatar.png')),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(18)),
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, __) => Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(3, (i) {
                  final t = ((_c.value * 3) - i).clamp(0.0, 1.0);
                  final lift = t < 0.5 ? t * 2 : (1 - t) * 2;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Transform.translate(
                      offset: Offset(0, -4 * lift),
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(color: kPrimaryColor.withOpacity(0.4 + 0.6 * lift), shape: BoxShape.circle),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
