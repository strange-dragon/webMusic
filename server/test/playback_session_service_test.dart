import 'dart:io';

import 'package:test/test.dart';
import 'package:ypm_server/services/playback_session_service.dart';
import 'package:ypm_server/src/auth.dart';
import 'package:ypm_server/src/config.dart';
import 'package:ypm_server/src/db.dart';
import 'package:ypm_core/ypm_core.dart';

void main() {
  late Directory temp;
  late Db db;
  late PlaybackSessionService playback;
  late int userId;
  late int otherUserId;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('webmusic_playback_session_');
    final config = ServerConfig(
      host: '127.0.0.1',
      port: 0,
      dataDir: temp.path,
      musicDir: temp.path,
      musicDirs: [temp.path],
      webDir: temp.path,
      publicUrl: '',
      repoUrl: 'https://github.com/strange-dragon/webMusic',
    );
    await config.prepare();
    db = Db.open(config);
    final auth = Auth(db);
    userId = auth.createUser('playback-user', 'playback-user-password').id;
    otherUserId = auth.createUser('playback-other', 'playback-other-password').id;
    playback = PlaybackSessionService(db);
  });

  tearDown(() async {
    db.close();
    await temp.delete(recursive: true);
  });

  group('v1 absolute control', () {
    const instance='page_instance_000001', secondPage='page_instance_000002';
    late String device;
    late String target;
    late int num;
    String intent([int? age]) =>
      (DateTime.now().millisecondsSinceEpoch-(age??0)).toString()+'-'+(++num).toRadixString(16).padLeft(32,'0');
    const track=Track(id:'a',name:'A',source:'music',duration:120000);
    Map<String,Object?> body(String id,[String action='pause']) =>
      {'intentId':id,'action':action,'target':target,if(action=='seekTo') 'positionMs':30000};
    Matcher code(String c)=>throwsA(isA<PlaybackSessionError>().having((e)=>e.code,'code',c));
    void grant(int uid) {
      db.writeState(uid,'mcpConfig',{'enabled':true,'requireAuth':true,'readOnly':false});
      playback.setControlGrant(uid,db.readStateVersion(uid,'mcpConfig').revision);
    }
    void publish({Track t=track,bool v1=true,bool extended=false,String page=instance}) {
      playback.writeSnapshot(userId,device,PlaybackQueueSnapshot(tracks:[t]),
        expectedRevision:playback.readSession(userId).revision,instance:page,controlV1:v1,controlExtended:extended);
    }
    setUp((){
      num=0;grant(userId);grant(otherUserId);
      device=playback.registerDevice(userId,name:'Synthetic browser',platform:'web').id;
      playback.claimPlayback(userId,device,instance:instance);publish();
      target=playback.controlTarget(userId)['target'] as String;
    });
    test('one click one durable command, same id other args or target rejected; correct scoped receipt',(){
      final id=intent(), q=body(id,'seekTo');
      expect(playback.submitControl(userId,q)['status'],'pending');
      final conf=db.config; db.close(); db=Db.open(conf);
      final restarted=PlaybackSessionService(db);
      expect(restarted.submitControl(userId,q)['status'],'pending');
      expect(db.query('SELECT count(*) AS n FROM playback_commands').single['n'],1);
      expect(()=>restarted.submitControl(userId,{...q,'positionMs':42}),code('intent_conflict'));
      expect(restarted.controlReceipt(otherUserId,id),isNull);
      expect(restarted.claimCommands(userId,device,instance:instance),isEmpty);
      final c=restarted.claimCommands(userId,device,instance:instance,controlV1:true).single;
      expect(c.command,'seekTo'); expect(c.payload['positionMs'],30000);
      expect(restarted.claimCommands(userId,device,instance:instance,controlV1:true),isEmpty);
      expect(restarted.submitControl(userId,q)['status'],'claimed');
      expect(restarted.completeCommand(userId,device,c.id,instance:instance,result:{'ok':true}),isFalse);
      for(var i=0;i<2;i++) {
        expect(restarted.completeCommand(userId,device,c.id,instance:instance,result:{'controlOutcome':'accepted_by_player'}),isTrue);
      }
      expect(restarted.completeCommand(userId,device,c.id,instance:instance,result:{'controlOutcome':'unknown'}),isFalse);
      expect(restarted.controlReceipt(userId,id)?['status'],'accepted_by_player');
    });
    test('same page progress write preserves target; track and lease changes invalidate it',(){
      final first=intent();playback.submitControl(userId,body(first));
      publish();expect(playback.controlTarget(userId)['target'],target);
      publish(t:const Track(id:'b',source:'music',name:'B'));
      expect(playback.controlTarget(userId)['target'],isNot(target));
      expect(playback.claimCommands(userId,device,instance:instance,controlV1:true),isEmpty);
      expect(playback.controlReceipt(userId,first)?['status'],'rejected');
      expect(()=>playback.submitControl(userId,body(intent())),code('target_changed'));
      playback.claimPlayback(userId,device,instance:secondPage,takeover:true);
      expect(playback.controlTarget(userId)['actions'],isEmpty);
      publish(page:secondPage);expect(playback.controlTarget(userId)['target'],isNot(target));
      playback.releasePlayback(userId,device,instance:secondPage);
      expect(playback.controlTarget(userId)['actions'],isEmpty);
    });
    test('grant revocation, changed native config and legacy snapshots fail closed',(){
      final id=intent();playback.submitControl(userId,body(id));
      db.writeState(userId,'mcpConfig',{'enabled':true,'requireAuth':true,'readOnly':false});
      expect(()=>playback.controlTarget(userId),code('control_disabled'));
      expect(playback.claimCommands(userId,device,instance:instance,controlV1:true),isEmpty);
      grant(userId);
      expect(playback.controlReceipt(userId,id),isNull);
      expect(()=>playback.submitControl(userId,body(id)),code('intent_conflict'));
      publish(v1:false);
      expect(playback.controlTarget(userId)['actions'],isEmpty);
    });
    test('unclaimed expiry vs claimed unknown, no automatic replay, and old intents are not reusable',(){
      final a=intent(),b=intent();playback.submitControl(userId,body(a));
      db.run('UPDATE playback_commands SET expires_at=0 WHERE control_intent=?',[a]);
      expect(playback.controlReceipt(userId,a)?['status'],'expired_before_claim');
      playback.submitControl(userId,body(b,'play'));
      playback.claimCommands(userId,device,instance:instance,controlV1:true);
      db.run('UPDATE playback_commands SET expires_at=0 WHERE control_intent=?',[b]);
      expect(playback.controlReceipt(userId,b)?['status'],'unknown');
      expect(playback.submitControl(userId,body(b,'play'))['status'],'unknown');
      expect(playback.claimCommands(userId,device,instance:instance,controlV1:true),isEmpty);
      expect(()=>playback.submitControl(userId,body(intent(60000))),code('intent_expired'));
    });
    test('actual consumer dispatch with fake engine: duplicate desired state, clock, stale track and bounds',(){
      var calls=0; double? pos;
      void apply(String act,{bool playing=false,bool active=true,int tick=1,String id='a',int ms=1200}) {
        dispatchAbsolutePlayback(command:{'_controlDeadlineTick':5,'command':act,'payload':{
          'controlVersion':1,'track':['music','a',0],'positionMs':ms}},active:active,clockTick:tick,
          source:'music',trackId:id,index:0,durationSeconds:10,playing:playing,play:(){calls++;},
          pause:(){calls++;},seek:(p){pos=p;calls++;});
      }
      apply('play');apply('play',playing:true);apply('pause');apply('pause',playing:true);apply('seekTo');
      expect(calls,3);expect(pos,1.2);
      for(final f in [()=>apply('play',tick:5),()=>apply('seekTo',ms:11000),()=>apply('play',id:'b'),
        ()=>apply('play',active:false),()=>apply('next')]) {
        expect(f,throwsA(isA<PlaybackControlRejected>()));
      }
      expect(calls,3);
    });
    test('extended volume and repeat are negotiated, scoped and not advertised to legacy callers', () {
      final oldTarget = target;
      final volume = {...body(intent(), 'setVolume'), 'volumePercent': 35};
      expect(
        () => playback.submitControl(userId, volume),
        code('invalid_control'),
      );
      publish(extended: true);
      final legacy = playback.controlTarget(userId);
      final extended = playback.controlTarget(userId, extended: true);
      expect(legacy['actions'], ['play', 'pause', 'seekTo']);
      expect(extended['actions'], [
        'play',
        'pause',
        'seekTo',
        'setVolume',
        'setRepeat',
      ]);
      target = extended['target'] as String;
      expect(target, isNot(oldTarget));
      final req = {...body(intent(), 'setVolume'), 'volumePercent': 35};
      expect(playback.submitControl(userId, req)['status'], 'pending');
      expect(
        () => playback.submitControl(userId, {...req, 'volumePercent': 40}),
        code('intent_conflict'),
      );
      final command = playback
          .claimCommands(
            userId,
            device,
            instance: instance,
            controlV1: true,
            controlExtended: true,
          )
          .single;
      expect(command.payload['track'], ['music', 'a', 0]);
      expect(command.payload['controlVersion'], 2);
      double? volumeValue;
      dispatchAbsolutePlayback(
        command: {
          '_controlDeadlineTick': 5,
          'command': command.command,
          'payload': command.payload,
        },
        active: true,
        clockTick: 1,
        source: 'music',
        trackId: 'a',
        index: 0,
        durationSeconds: 120,
        playing: true,
        play: () {},
        pause: () {},
        seek: (_) {},
        volume: (v) => volumeValue = v,
      );
      expect(volumeValue, 0.35);
      expect(
        playback.completeCommand(
          userId,
          device,
          command.id,
          instance: instance,
          result: {'controlOutcome': 'accepted_by_player'},
        ),
        isTrue,
      );
      final repeat = {...body(intent(), 'setRepeat'), 'repeatMode': 'one'};
      playback.submitControl(userId, repeat);
      expect(
        playback.claimCommands(
          userId,
          device,
          instance: instance,
          controlV1: true,
        ),
        isEmpty,
      );
      expect(
        playback.controlReceipt(
          userId,
          repeat['intentId'] as String,
        )?['status'],
        'rejected',
      );
      expect(
        () => playback.submitControl(userId, {
          ...body(intent(), 'setVolume'),
          'volumePercent': 101,
        }),
        code('invalid_control'),
      );
      expect(
        () => playback.submitControl(userId, {
          ...body(intent(), 'setRepeat'),
          'repeatMode': 'bad',
        }),
        code('invalid_control'),
      );
      publish(extended: false);
      expect(playback.controlTarget(userId, extended: true)['actions'], [
        'play',
        'pause',
        'seekTo',
      ]);
    });
    test('adjacent selection binds source and destination, acknowledges after track moves, rejects reacquired lease', (){
      const b=Track(id:'b',name:'B',source:'music');
      const c=Track(id:'c',name:'C',source:'music');
      void queueAt(int i,{List<Track> tracks=const [track,b,c]}) {
        playback.writeSnapshot(userId,device,PlaybackQueueSnapshot(tracks:tracks,index:i),
          expectedRevision:playback.readSession(userId).revision,instance:instance,controlV1:true,controlExtended:true,controlAdjacent:true);
      }
      queueAt(0);
      final discovered=playback.controlTarget(userId,extended:true,adjacent:true);
      expect(discovered['actions'],contains('selectNext'));
      expect(discovered['actions'],isNot(contains('selectPrevious')));
      expect(playback.controlTarget(userId,extended:true)['actions'],isNot(contains('selectNext')));
      target=discovered['target'] as String;
      final id=intent();
      final q=body(id,'selectNext');
      playback.submitControl(userId,q);
      final command=playback.claimCommands(userId,device,instance:instance,controlV1:true,controlExtended:true,controlAdjacent:true).single;
      expect(command.payload['destination'],['music','b',1]);
      final envelope={'_controlDeadlineTick':5,'command':command.command,'payload':command.payload};
      int selected=-1;
      void run(List<Track> tracks) => dispatchAbsolutePlayback(
        command:envelope,active:true,clockTick:1,source:'music',trackId:'a',index:0,durationSeconds:100,playing:true,
        play:(){},pause:(){},seek:(_){},queue:tracks,selectQueue:(i)=>selected=i);
      expect(()=>run([track,c,b]),throwsA(isA<PlaybackControlRejected>()));
      expect(selected,-1);run([track,b,c]);expect(selected,1);
      // The post-action snapshot may reach the server before the receipt.
      queueAt(1);
      expect(playback.completeCommand(userId,device,command.id,instance:instance,result:{'controlOutcome':'accepted_by_player'}),isTrue);
      expect(playback.submitControl(userId,q)['status'],'accepted_by_player');
      target=playback.controlTarget(userId,adjacent:true)['target'] as String;
      final second=intent();playback.submitControl(userId,body(second,'selectNext'));
      final claimed=playback.claimCommands(userId,device,instance:instance,controlV1:true,controlAdjacent:true).single;
      playback.releasePlayback(userId,device,instance:instance);
      playback.claimPlayback(userId,device,instance:instance);
      queueAt(2);
      expect(playback.completeCommand(userId,device,claimed.id,instance:instance,result:{'controlOutcome':'accepted_by_player'}),isFalse);
      expect(playback.controlReceipt(userId,second)?['status'],'unknown');
    });
    test('relative and ambiguous actions, malformed seek, arbitrary payload all rejected',(){
      for(final q in <Map<String,Object?>>[body(intent(),'next'),body(intent(),'togglePlay'),
        {...body(intent()),'positionMs':null},{...body(intent(),'seekTo'),'positionMs':2.7},
        {...body(intent(),'seekTo'),'positionMs':200000},{...body(intent()),'arbitrary':'no'}]) {
        expect(()=>playback.submitControl(userId,q),code('invalid_control'));
      }
    });
  });

  test('devices and playback leases are isolated by account', () {
    final device = playback.registerDevice(
      userId,
      name: 'Desktop',
      platform: 'web',
    );
    expect(playback.listDevices(userId), hasLength(1));
    expect(playback.listDevices(otherUserId), isEmpty);

    final session = playback.claimPlayback(userId, device.id);
    expect(session.activeDeviceId, device.id);
    expect(session.leaseExpiresAt, greaterThan(0));

    expect(
      () => playback.heartbeat(otherUserId, device.id),
      throwsA(isA<PlaybackSessionError>()),
    );
  });

  test('active device lease prevents silent takeover and supports explicit handoff', () {
    final first = playback.registerDevice(
      userId,
      name: 'Desktop',
      platform: 'web',
    );
    final second = playback.registerDevice(
      userId,
      name: 'Phone',
      platform: 'android',
    );
    playback.claimPlayback(userId, first.id);

    expect(
      () => playback.claimPlayback(userId, second.id),
      throwsA(
        isA<PlaybackSessionError>().having(
          (e) => e.code,
          'code',
          'device_in_use',
        ),
      ),
    );

    final taken = playback.claimPlayback(userId, second.id, takeover: true);
    expect(taken.activeDeviceId, second.id);
  });

  test('snapshot writes require the active device and optimistic revision', () {
    final device = playback.registerDevice(
      userId,
      name: 'Desktop',
      platform: 'web',
    );
    playback.claimPlayback(userId, device.id);
    const snapshot = PlaybackQueueSnapshot(
      tracks: [Track(id: 'track-1', source: 'source-a', name: 'Track')],
      positionMs: 12345,
      playing: true,
    );

    final saved = playback.writeSnapshot(
      userId,
      device.id,
      snapshot,
      expectedRevision: 0,
    );
    expect(saved.revision, 1);
    expect(saved.snapshot.positionMs, 12345);
    expect(saved.snapshot.playing, isTrue);

    expect(
      () => playback.writeSnapshot(
        userId,
        device.id,
        snapshot,
        expectedRevision: 0,
      ),
      throwsA(
        isA<PlaybackSessionError>().having(
          (e) => e.code,
          'code',
          'revision_conflict',
        ),
      ),
    );
  });

  test('remote commands are delivered only to the active device and acknowledged', () {
    final first = playback.registerDevice(
      userId,
      name: 'Desktop',
      platform: 'web',
    );
    final second = playback.registerDevice(
      userId,
      name: 'Phone',
      platform: 'android',
    );
    playback.claimPlayback(userId, first.id);
    final command = playback.enqueueCommand(
      userId,
      'seekTo',
      payload: {'positionMs': 90000},
    );

    expect(
      () => playback.claimCommands(userId, second.id),
      throwsA(isA<PlaybackSessionError>()),
    );
    final received = playback.claimCommands(userId, first.id);
    expect(received, hasLength(1));
    expect(received.single.id, command.id);
    expect(received.single.payload['positionMs'], 90000);
    expect(
      () => playback.completeCommand(userId, second.id, command.id),
      throwsA(isA<PlaybackSessionError>()),
    );
    expect(
      playback.completeCommand(userId, first.id, command.id),
      isTrue,
    );
  });

  test('revoking an active device clears its lease and queued commands', () {
    final device = playback.registerDevice(
      userId,
      name: 'Desktop',
      platform: 'web',
    );
    playback.claimPlayback(userId, device.id);
    playback.enqueueCommand(userId, 'pause');

    expect(playback.revokeDevice(userId, device.id), isTrue);
    expect(playback.readSession(userId).activeDeviceId, isNull);
    expect(playback.listDevices(userId), isEmpty);
  });

  test(
    'legacy stored state and a tokenless playback lease survive migration',
    () {
      const key = 'doc:prefs.json';
      db.writeState(userId, key, {'volume': 17});
      final old = playback.registerDevice(
        userId,
        name: 'Old client',
        platform: 'android',
      );
      playback.claimPlayback(userId, old.id);
      final command = playback.enqueueCommand(userId, 'next');
      expect(playback.claimCommands(userId, old.id).single.id, command.id);

      // Recreate the exact earlier column layout around existing real records.
      db.run('DROP INDEX playback_devices_registration');
      db.run('ALTER TABLE playback_devices DROP COLUMN registration_key');
      db.run('ALTER TABLE playback_sessions DROP COLUMN lease_instance');
      db.run('ALTER TABLE playback_commands DROP COLUMN target_instance');
      db.run('ALTER TABLE state DROP COLUMN deleted');
      db.run('ALTER TABLE state DROP COLUMN revision');
      final config = db.config;
      db.close();
      db = Db.open(config);
      playback = PlaybackSessionService(db);

      final restored = db.readStateVersion(userId, key);
      expect(restored.present, isTrue);
      expect(restored.revision, 1);
      expect(restored.value, {'volume': 17});
      expect(playback.ownsLease(userId, old.id, ''), isTrue);
      expect(playback.completeCommand(userId, old.id, command.id), isTrue);
    },
  );
}
