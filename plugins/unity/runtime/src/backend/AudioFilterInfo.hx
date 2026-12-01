package backend;

#if !no_backend_docs
/**
 * What the Unity audio backend keeps about a filter that is on a bus.
 * Only the main thread uses it.
 */
#end
@:structInit
class AudioFilterInfo {

    #if !no_backend_docs
    /** The id of the filter */
    #end
    public var id:Int;

    #if !no_backend_docs
    /** The bus the filter is on */
    #end
    public var bus:Int;

    #if !no_backend_docs
    /** The filter, whose params are read from here */
    #end
    public var filter:ceramic.AudioFilter;

    #if !no_backend_docs
    /** Called once the worklet of the filter processed its first block */
    #end
    public var onReady:(bus:Int)->Void;

    #if !no_backend_docs
    /** The params of the filter changed and were not given to the engine yet */
    #end
    public var paramsDirty:Bool = false;

}
