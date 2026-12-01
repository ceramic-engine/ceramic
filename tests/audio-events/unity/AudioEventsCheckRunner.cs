using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;

// Copied into the exported project by tests/audio-events/check.sh: plays the
// scene of the app in the editor run in batch mode, with the audio output of
// the editor muted, and quits the editor once the app printed its result.
//
// "Mute Audio" is a setting the editor keeps from a session to the next, for
// every project: it is put back as it was before the editor quits.
[InitializeOnLoad]
public static class AudioEventsCheckRunner
{
    const string Key = "CeramicAudioEventsCheck";

    const string WasMutedKey = "CeramicAudioEventsCheckWasMuted";

    static AudioEventsCheckRunner()
    {
        // Entering play mode reloads the scripts: listen again
        if (SessionState.GetBool(Key, false))
        {
            EditorUtility.audioMasterMute = true;
            Application.logMessageReceived += OnLog;
        }
    }

    public static void Run()
    {
        SessionState.SetBool(Key, true);
        // Nothing must be heard on the machine that runs the checks
        SessionState.SetBool(WasMutedKey, EditorUtility.audioMasterMute);
        EditorUtility.audioMasterMute = true;
        Application.logMessageReceived += OnLog;
        EditorSceneManager.OpenScene("Assets/Scenes/CeramicScene.unity");
        EditorApplication.EnterPlaymode();
    }

    static void OnLog(string message, string stackTrace, LogType type)
    {
        if (message.Contains("audio events: ") && message.Contains(" checks, "))
        {
            int code = message.Contains(" checks, 0 failed") ? 0 : 1;
            EditorApplication.delayCall += () =>
            {
                EditorUtility.audioMasterMute = SessionState.GetBool(WasMutedKey, false);
                EditorApplication.Exit(code);
            };
        }
    }
}
