part of 'robot.dart';

/// 音频目录属于设备。上传后须在连接设备时执行保存或播放。
class AudioClip {
  const AudioClip({
    required this.id,
    required this.name,
    required this.size,
    this.saved = false,
    this.expired = false,
  });
  final String id, name;
  final int size;
  final bool saved, expired;

  factory AudioClip._from(Map value) => AudioClip(
    id: value['id'] as String,
    name: value['name'] as String,
    size: value['size'] as int,
    saved: value['saved'] == true,
    expired: value['expired'] == true,
  );
}

class AudioLibrary {
  const AudioLibrary({
    required this.clips,
    required this.capacity,
    required this.used,
    required this.limit,
  });
  final List<AudioClip> clips;
  final int capacity, used, limit;
}

/// 仅用于单次文本播报。实时对讲沿用原声。
class SpeechVoice {
  const SpeechVoice(this.id, this.name);
  final String id, name;
}

class _SampleAudio {
  final clips = <AudioClip>[
    const AudioClip(
      id: 'sample-1',
      name: '巡检提示.mp3',
      size: 183200,
      saved: true,
    ),
    const AudioClip(id: 'sample-2', name: '通行提醒.wav', size: 482400),
  ];
  int next = 3;
}

final _sampleLibraries = Expando<Map<(String, String), _SampleAudio>>();

extension AudioTools on RobotSdk {
  static const _defaultPhrases = [
    '请让一让，机器人正在通过',
    '前方施工，请绕行',
    '您已进入监控区域，请注意安全',
    '请配合现场检查，谢谢',
    '请保持安全距离',
    '现场情况正常',
  ];

  String _phrase(String value) {
    final text = value.trim();
    if (text.isEmpty ||
        text.length > 100 ||
        RegExp(r'[\x00-\x1f\x7f-\x9f]').hasMatch(text)) {
      throw const RobotException('请输入 1 到 100 个字符，不含控制字符');
    }
    return text;
  }

  /// 偏好由 SDK 按当前账号保存。空列表表示用户主动删光了快捷语。
  Future<List<String>> readPhrases() async {
    if (!_loggedIn) throw const RobotException('请先登录', expired: true);
    final raw = await readPreferences('phrases');
    if (raw == null) return [..._defaultPhrases];
    try {
      final values = jsonDecode(raw);
      if (values is List) {
        return values
            .whereType<String>()
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty && s.length <= 100)
            .toSet()
            .toList();
      }
    } on FormatException {
      throw const RobotException('快捷语读取失败，请检查本地数据');
    }
    throw const RobotException('快捷语格式错误');
  }

  Future<void> writePhrases(List<String> phrases) async {
    final values = phrases.map(_phrase).toList();
    if (values.toSet().length != values.length)
      throw const RobotException('已存在相同快捷语');
    await writePreferences('phrases', jsonEncode(values));
  }

  _SampleAudio _sampleAudio(String sn) {
    if (!_loggedIn) throw const RobotException('请先登录', expired: true);
    if (_locked) throw const RobotException('控制已锁定');
    if (!_demoDevices.any((device) => device.sn == sn && device.enabled)) {
      throw const RobotException('设备不可用');
    }
    final libraries = _sampleLibraries[this] ??= {};
    return libraries[(_demoUser, sn)] ??= _SampleAudio();
  }

  /// 请在设备详情中确认目标设备后调用。用户取消文件选择时返回 null。
  /// 离线演示只生成样本，不读取本机音频。
  Future<AudioClip?> uploadAudio(String sn) async {
    if (demo) {
      final sample = _sampleAudio(sn);
      if (sample.clips.length >= 64) throw const RobotException('音频库已满');
      final n = sample.next++;
      final item = AudioClip(
        id: 'sample-$n',
        name: '模拟上传 $n.mp3',
        size: 367000,
      );
      sample.clips.insert(0, item);
      return item;
    }
    final value = await _feature('audioUpload', {'sn': sn});
    return value == null ? null : AudioClip._from(value as Map);
  }

  Future<AudioLibrary> audioLibrary(String sn) async {
    if (demo) {
      final clips = _sampleAudio(sn).clips;
      return AudioLibrary(
        clips: List.unmodifiable(clips),
        capacity: 64,
        used: clips.fold<int>(0, (total, c) => total + c.size),
        limit: 512 << 20,
      );
    }
    final result = await _feature('audioLibrary', {'sn': sn}) as Map;
    return AudioLibrary(
      clips: List.unmodifiable(
        (result['clips'] as List).map((c) => AudioClip._from(c as Map)),
      ),
      capacity: result['capacity'] as int,
      used: result['used'] as int,
      limit: result['limit'] as int,
    );
  }

  void _sampleChange(String sn, String id, {bool delete = false}) {
    final clips = _sampleAudio(sn).clips;
    final index = clips.indexWhere((c) => c.id == id);
    if (index < 0) throw const RobotException('音频不存在，请刷新');
    final clip = clips[index];
    if (delete) {
      clips.removeAt(index);
    } else {
      clips[index] = AudioClip(
        id: id,
        name: clip.name,
        size: clip.size,
        saved: true,
      );
    }
  }

  Future<void> saveAudio(String sn, String id) async {
    if (demo) {
      _sampleChange(sn, id);
      return;
    }
    await _feature('audioSync', {'sn': sn, 'id': id});
  }

  /// 先由设备确认移除文件，再删除目录记录。调用前必须确认。
  Future<void> deleteAudio(
    String sn,
    String id, {
    required bool confirmed,
  }) async {
    if (!confirmed) throw const RobotException('请确认删除音频');
    if (demo) {
      _sampleChange(sn, id, delete: true);
      return;
    }
    await _feature('audioDelete', {'sn': sn, 'id': id, 'confirmed': true});
  }

  void _checkPlayback(int count, int interval) {
    if (count < 1 || count > 1000 || interval < 0 || interval > 3600) {
      throw const RobotException('次数须为 1 至 1000，间隔须为 0 至 3600 秒');
    }
  }

  /// 次数包含首次播放，间隔单位为秒。多次播放由设备执行。
  Future<void> playAudio(
    String sn,
    String id, {
    int count = 1,
    int interval = 0,
  }) async {
    _checkPlayback(count, interval);
    if (demo) {
      _sampleChange(sn, id);
      return;
    }
    await _feature('audioPlay', {
      'sn': sn,
      'id': id,
      'count': count,
      'interval': interval,
    });
  }

  Future<void> stopAudio(String sn) async {
    if (demo) {
      _sampleAudio(sn);
      return;
    }
    await _feature('audioStop', {'sn': sn});
  }

  Future<List<SpeechVoice>> speechVoices(String sn) async {
    if (demo) {
      _sampleAudio(sn);
      return const [SpeechVoice('sample', '模拟音色')];
    }
    final list = await _feature('ttsVoices', {'sn': sn}) as List;
    return list
        .map((v) => SpeechVoice(v['id'] as String, v['name'] as String))
        .toList(growable: false);
  }

  Future<void> speakText(
    String sn,
    String text, {
    int count = 1,
    int interval = 0,
    SpeechVoice? voice,
  }) async {
    final value = _phrase(text);
    _checkPlayback(count, interval);
    if (voice != null && count != 1) throw const RobotException('选择音色后只支持单次播报');
    if (demo) {
      _sampleAudio(sn);
      return action('speak', value);
    }
    await _feature('ttsSpeak', {
      'sn': sn,
      'text': value,
      'count': count,
      'interval': interval,
      if (voice != null) 'voice': voice.id,
    });
  }

  Future<void> stopSpeech(String sn) async {
    if (demo) {
      _sampleAudio(sn);
      return action('stopSpeak');
    }
    await _feature('ttsStop', {'sn': sn});
  }
}
