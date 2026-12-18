import 'package:flutter/material.dart';
import '../services/naseh_ai_service.dart';
import 'naseh_message.dart';
import 'package:provider/provider.dart';
import '../theme.dart';
import '../providers/budget_provider.dart';
import '../providers/language_provider.dart';
import '../screens/ai_advisor_screen.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

class FloatingNasehChat extends StatefulWidget {
  final int currentTabIndex;
  const FloatingNasehChat({super.key, required this.currentTabIndex});

  @override
  State<FloatingNasehChat> createState() => _FloatingNasehChatState();
}

class _FloatingNasehChatState extends State<FloatingNasehChat> with SingleTickerProviderStateMixin {
  late AnimationController _floatController;
  late Animation<double> _floatAnimation;
  bool _isOpen = false;
  final TextEditingController _msgCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  List<ChatMessage> get _messages => AIAdvisorScreen.messages;
  bool _isLoading = false;
  Offset _offset = const Offset(20, 160); // Raised to avoid overlap with FAB

  @override
  void initState() {
    super.initState();
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _floatAnimation = Tween<double>(begin: 0, end: 12).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _floatController.dispose();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _toggleChat() {
    setState(() {
      _isOpen = !_isOpen;
    });
    if (_isOpen) {
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(_scrollCtrl.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _messages.add(ChatMessage(text, true));
      _isLoading = true;
      _msgCtrl.clear();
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
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    // Show Naseh on all screens now as requested

    // Position based on saved offset
    final chatBottom = _offset.dy + 75;
    final chatSide = _offset.dx;
    return Stack(
      children: [
        if (_isOpen)
          Positioned(
            bottom: chatBottom, 
            right: isRtl ? null : chatSide,
            left: isRtl ? chatSide : null,
            child: PointerInterceptor(
              child: Material(
                elevation: 12,
                borderRadius: BorderRadius.circular(20),
                color: kSurfaceColor,
                child: Container(
                  width: (MediaQuery.of(context).size.width - 40).clamp(260.0, 360.0),
                  height: (MediaQuery.of(context).size.height - chatBottom - 80).clamp(300.0, 500.0),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const CircleAvatar(
                                radius: 14,
                                backgroundImage: AssetImage('assets/naseh_avatar.png'),
                              ),
                              const SizedBox(width: 10),
                              Text(context.t('Naseh'), style: const TextStyle(fontWeight: FontWeight.bold)),
                            ],
                          ),
                          IconButton(onPressed: _toggleChat, icon: const Icon(Icons.close, size: 20)),
                        ],
                      ),
                      const Divider(height: 20, color: Colors.white10),
                      Expanded(
                        child: ListView.builder(
                          controller: _scrollCtrl,
                          itemCount: _messages.length,
                          itemBuilder: (context, index) {
                            final msg = _messages[index];
                            return _buildMiniBubble(msg);
                          },
                        ),
                      ),
                      if (_isLoading)
                        const LinearProgressIndicator(minHeight: 2, backgroundColor: Colors.transparent, color: kPrimaryColor),
                      const SizedBox(height: 10),
                      _buildInput(),
                    ],
                  ),
                ),
              ),
            ),
          ),
        AnimatedBuilder(
          animation: _floatAnimation,
          builder: (context, child) {
            return Positioned(
              bottom: _offset.dy + _floatAnimation.value,
              right: isRtl ? null : _offset.dx,
              left: isRtl ? _offset.dx : null,
              child: PointerInterceptor(
                child: Column(
                  crossAxisAlignment: isRtl ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                  children: [
                    if (!_isOpen)
                      _buildTooltip(isRtl),
                    const SizedBox(height: 8),
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onPanUpdate: (details) {
                          setState(() {
                            _offset = Offset(
                              _offset.dx + (isRtl ? details.delta.dx : -details.delta.dx),
                              _offset.dy - details.delta.dy,
                            );
                          });
                        },
                        onTap: _toggleChat,
                        child: Container(
                          width: 65,
                          height: 65,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(color: kPrimaryColor.withOpacity(0.3), blurRadius: 15, spreadRadius: 2),
                            ],
                            border: Border.all(color: kPrimaryColor, width: 2),
                            image: const DecorationImage(
                              image: AssetImage('assets/naseh_avatar.png'),
                              fit: BoxFit.cover,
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
        ),
      ],
    );
  }

  Widget _buildTooltip(bool isRtl) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: kPrimaryColor,
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(12),
          topRight: const Radius.circular(12),
          bottomLeft: isRtl ? Radius.zero : const Radius.circular(12),
          bottomRight: isRtl ? const Radius.circular(12) : Radius.zero,
        ),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 5),
        ],
      ),
      child: Text(
        context.t('ask_naseh'),
        style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 12),
      ),
    );
  }

  Widget _buildMiniBubble(ChatMessage msg) {
    final isUser = msg.isUser;
    return Align(
      alignment: isUser ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        constraints: const BoxConstraints(maxWidth: 300),
        decoration: BoxDecoration(
          color: isUser ? kPrimaryColor : Colors.white.withOpacity(0.06),
          borderRadius: BorderRadius.circular(14),
          border: msg.isError ? Border.all(color: Colors.redAccent.withOpacity(0.5)) : null,
        ),
        child: isUser
            ? Text(
                msg.text,
                textDirection: nasehIsArabic(msg.text) ? TextDirection.rtl : TextDirection.ltr,
                style: const TextStyle(color: Colors.black, fontSize: 13.5, fontWeight: FontWeight.w500),
              )
            : NasehMessage(text: msg.text, fontSize: 13.5, color: msg.isError ? Colors.redAccent.shade100 : Colors.white),
      ),
    );
  }

  Widget _buildInput() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _msgCtrl,
            maxLines: 4,
            minLines: 1,
            keyboardType: TextInputType.multiline,
            cursorColor: kPrimaryColor,
            style: const TextStyle(fontSize: 14, color: Colors.white),
            decoration: InputDecoration(
              hintText: context.t('Ask the AI Advisor...'),
              hintStyle: const TextStyle(color: Colors.white38),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
              fillColor: Colors.white.withOpacity(0.05),
              filled: true,
            ),
          ),
        ),
        IconButton(onPressed: _sendMessage, icon: const Icon(Icons.send, color: kPrimaryColor, size: 20)),
      ],
    );
  }
}
