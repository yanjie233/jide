import 'package:material_ui/material_ui.dart';

import 'cloud_controller.dart';
import 'domain.dart';

class ConnectionPage extends StatefulWidget {
  final TaskStore store;
  final CloudController cloud;
  const ConnectionPage({super.key, required this.store, required this.cloud});
  @override
  State<ConnectionPage> createState() => _ConnectionPageState();
}

class _ConnectionPageState extends State<ConnectionPage> {
  late final server = TextEditingController(text: widget.cloud.server);
  final code = TextEditingController();
  late final name = TextEditingController(
    text: widget.cloud.deviceName ?? '我的手机',
  );
  late final base = TextEditingController(text: s.aiBaseUrl);
  late final model = TextEditingController(text: s.model);
  final keyInput = TextEditingController();
  late final timeout = TextEditingController(text: '${s.aiTimeoutSeconds}');
  final aiForm = GlobalKey<FormState>();
  final cloudForm = GlobalKey<FormState>();
  late String mode = s.aiMode;
  bool busy = false;
  Settings get s => widget.store.settings;
  CloudController get cloud => widget.cloud;
  @override
  void dispose() {
    for (final c in [server, code, name, base, model, keyInput, timeout]) {
      c.dispose();
    }
    super.dispose();
  }

  void toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String? url(String? value) {
    final u = Uri.tryParse((value ?? '').trim());
    return u == null ||
            u.scheme != 'https' ||
            u.host.isEmpty ||
            u.userInfo.isNotEmpty ||
            u.hasQuery ||
            u.hasFragment
        ? '请输入有效的 HTTPS 地址'
        : null;
  }

  Future<void> pair() async {
    if (!cloudForm.currentState!.validate()) return;
    setState(() => busy = true);
    try {
      await cloud.pair(server.text, code.text, name.text);
      code.clear();
      toast(
        cloud.status == CloudStatus.synced
            ? '配对成功，已同步'
            : '配对成功，${cloud.error ?? '等待同步'}',
      );
    } catch (e) {
      toast(
        e is FormatException ? e.message.toString() : '无法连接服务器，请检查地址、网络和配对码',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> saveAI() async {
    if (!aiForm.currentState!.validate()) return;
    try {
      if (keyInput.text.isNotEmpty) await cloud.saveAIKey(keyInput.text.trim());
      s.aiMode = mode;
      s.aiBaseUrl = base.text.trim().replaceFirst(RegExp(r'/+$'), '');
      s.model = model.text.trim();
      s.aiTimeoutSeconds = int.parse(timeout.text);
      await widget.store.persist();
      keyInput.clear();
      if (mounted) setState(() {});
      toast('AI 配置已保存，失败或超时会自动回退本地解析');
    } catch (_) {
      toast('AI 密钥保存失败，请重试');
    }
  }

  Widget heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 22, bottom: 12),
    child: Text(
      text,
      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
    ),
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: cloud,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text('云端同步与 AI')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          heading('云端同步'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              cloud.status == CloudStatus.synced
                  ? Icons.cloud_done_outlined
                  : cloud.status == CloudStatus.syncing
                  ? Icons.cloud_sync_outlined
                  : Icons.cloud_off_outlined,
            ),
            title: Text(cloud.label),
            subtitle: Text(
              cloud.error ??
                  (cloud.lastSync == null
                      ? '等待同步'
                      : '最近同步 ${dateText(DateTime.tryParse(cloud.lastSync!))}'),
            ),
            trailing: TextButton(
              onPressed: busy
                  ? null
                  : () async {
                      await cloud.sync();
                      toast(cloud.error ?? '同步完成');
                    },
              child: const Text('立即同步'),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('自动同步'),
            subtitle: const Text('本地变更后自动上传，打开 App 时检查云端更新'),
            value: s.autoSync,
            onChanged: (value) async {
              s.autoSync = value;
              await widget.store.persist();
              if (value) await cloud.sync();
              if (mounted) setState(() {});
            },
          ),
          Form(
            key: cloudForm,
            child: Column(
              children: [
                TextFormField(
                  key: const Key('cloudServer'),
                  controller: server,
                  decoration: const InputDecoration(labelText: '服务器地址'),
                  validator: url,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: name,
                  decoration: const InputDecoration(labelText: '设备名称'),
                  maxLength: 80,
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? '请填写设备名称' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  key: const Key('pairCode'),
                  controller: code,
                  decoration: const InputDecoration(
                    labelText: '一次性配对码',
                    helperText: '从服务器管理页生成',
                  ),
                  autocorrect: false,
                  validator: (v) =>
                      v == null || v.trim().isEmpty ? '请填写配对码' : null,
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        onPressed: busy ? null : pair,
                        child: Text(
                          busy
                              ? '连接中…'
                              : cloud.paired
                              ? '重新配对'
                              : '连接并配对',
                        ),
                      ),
                    ),
                    if (cloud.paired)
                      TextButton(
                        onPressed: busy
                            ? null
                            : () async {
                                await cloud.disconnect();
                                if (mounted) setState(() {});
                                toast('已断开，本地任务保留');
                              },
                        child: const Text('断开'),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            '任务先存本机再上传。更换服务器后重新配对；删除操作会同步到其他设备。离线期间仍可记录，自动重试在 App 打开时执行。',
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const Divider(height: 36),
          heading('AI 录入'),
          const Text('一句话先保存到本机。服务器 AI 在后台识别，完成后更新原任务；断网或失败会保留本地结果。'),
          const SizedBox(height: 16),
          Form(
            key: aiForm,
            child: Column(
              children: [
                DropdownButtonFormField<String>(
                  key: const Key('aiMode'),
                  initialValue: mode,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: '解析方式'),
                  items: const [
                    DropdownMenuItem(value: 'server', child: Text('服务器 AI 配置')),
                    DropdownMenuItem(
                      value: 'local',
                      child: Text('App 内配置 OpenAI 兼容接口'),
                    ),
                    DropdownMenuItem(value: 'off', child: Text('仅本地解析')),
                  ],
                  onChanged: (v) => setState(() => mode = v!),
                ),
                if (mode == 'server')
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      '使用管理页中的 AI 地址、模型和密钥。请先配对云端；未配置或失败时会回退本地。',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ),
                if (mode == 'local') ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: base,
                    decoration: const InputDecoration(
                      labelText: 'OpenAI 兼容地址',
                      hintText: 'https://api.example.com/v1',
                    ),
                    validator: url,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: model,
                    decoration: const InputDecoration(labelText: '模型名称'),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? '请填写模型名称' : null,
                    autocorrect: false,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: keyInput,
                    obscureText: true,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: 'API Key',
                      helperText: cloud.hasAIKey
                          ? '已保存；留空保留原密钥'
                          : '密钥保存在本机安全存储，不会同步',
                    ),
                  ),
                  if (cloud.hasAIKey)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () async {
                          await cloud.saveAIKey('');
                          if (mounted) setState(() {});
                          toast('本机 AI 密钥已清除');
                        },
                        child: const Text('清除已有密钥'),
                      ),
                    ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('aiTimeout'),
                  controller: timeout,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: mode == 'server'
                        ? '云端 AI 处理时间 / 秒'
                        : 'AI 超时 / 秒',
                    helperText: mode == 'server'
                        ? '后台至少等待 60 秒，不阻塞输入；上限仍受服务器配置约束'
                        : '1–120 秒，失败时保留本地任务',
                  ),
                  validator: (v) {
                    final n = int.tryParse(v ?? '');
                    return n == null || n < 1 || n > 120 ? '请输入 1–120 秒' : null;
                  },
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: saveAI,
                    child: const Text('保存 AI 配置'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
