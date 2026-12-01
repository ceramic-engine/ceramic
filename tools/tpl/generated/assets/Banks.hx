package assets;

import assets.AllAssets;

#if !macro
@:build(ceramic.macros.AudioBanksMacro.buildNames())
#end
class Banks {}
