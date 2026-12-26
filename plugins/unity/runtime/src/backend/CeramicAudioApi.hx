package backend;

import unityengine.AudioClip;

#if !no_backend_docs
/**
 * The audio engine of ceramic for Unity, as the main thread drives it.
 *
 * The engine itself is unmanaged C# compiled by Burst (`plugins/unity/audio/cs`):
 * it mixes every voice, bus and filter, on the audio thread, without any
 * object of the garbage collector. This class is what the main thread calls:
 * nothing of it runs on the audio thread.
 */
#end
@:native('CeramicAudio.Api')
extern class CeramicAudioApi {

    static function Init(filterHost:Bool):Void;

    static function UsesGenerator():Bool;

    static function Blocks():Float;

    static function RanManaged():Bool;

    static function MaxBlockGap():Float;

    static function ResetMaxBlockGap():Void;

    static function OutputSampleRate():Int;

    static function DspLoad():Single;

    static function Update():Void;

    static function Flush():Void;

    static function PollEnded():Int;

    static function PollFilterReady():Int;

    static function CreateSound(interleaved:cs.NativeArray<Single>, frames:Int, channels:Int, sampleRate:Int):Int;

    static function BeginSoundFromClip(clip:AudioClip):Int;

    static function ContinueSoundFromClip(load:Int, seconds:Float):Int;

    static function CancelSoundFromClip(load:Int):Void;

    static function DestroySound(id:Int):Void;

    static function SoundFrames(id:Int):Int;

    static function SoundChannels(id:Int):Int;

    static function SoundSampleRate(id:Int):Int;

    static function SoundDuration(id:Int):Float;

    static function SoundSamples(id:Int):cs.NativeArray<Single>;

    static function Play(sound:Int, volume:Single, pan:Single, pitch:Single, position:Float, loop:Bool, bus:Int):Int;

    static function Time():Float;

    static function MasterPeak():Single;

    static function BusPeak(bus:Int):Single;

    static function PlayAt(sound:Int, volume:Single, pan:Single, pitch:Single, position:Float, loop:Bool, bus:Int, time:Float):Int;

    static function SetLoopRegion(handle:Int, start:Float, end:Float):Void;

    static function SetEndPosition(handle:Int, position:Float):Void;

    static function FadeVolume(handle:Int, volume:Single, duration:Float):Void;

    static function FadeBusVolume(bus:Int, volume:Single, duration:Float):Void;

    static function Stop(handle:Int):Void;

    static function Pause(handle:Int):Void;

    static function Resume(handle:Int):Void;

    static function SetVolume(handle:Int, volume:Single):Void;

    static function SetPan(handle:Int, pan:Single):Void;

    static function SetPitch(handle:Int, pitch:Single):Void;

    static function SetLoop(handle:Int, loop:Bool):Void;

    static function SetPosition(handle:Int, position:Float):Void;

    static function IsValid(handle:Int):Bool;

    static function GetPosition(handle:Int):Float;

    static function SetBusVolume(bus:Int, volume:Single):Void;

    static function AddFilter(bus:Int, filterId:Int, typeId:Int, values:cs.NativeArray<Float>, count:Int):Bool;

    static function RemoveFilter(filterId:Int):Void;

    static function SetFilterParams(filterId:Int, values:cs.NativeArray<Float>, count:Int):Void;

}
