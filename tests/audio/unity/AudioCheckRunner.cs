using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;

// Copied into the exported project by tests/audio/check.sh: plays the scene
// of the app in the editor run in batch mode, and quits the editor once the
// app printed its result.
[InitializeOnLoad]
public static class AudioCheckRunner
{
    const string Key = "CeramicAudioCheck";

    static AudioCheckRunner()
    {
        // Entering play mode reloads the scripts: listen again
        if (SessionState.GetBool(Key, false))
        {
            EditorUtility.audioMasterMute = false;
            Application.logMessageReceived += OnLog;
        }
    }

    public static void Run()
    {
        SessionState.SetBool(Key, true);
        // The levels are read where the sound leaves the audio listener:
        // with "Mute Audio" on, a setting the editor keeps from a session to
        // the next, nothing gets there
        EditorUtility.audioMasterMute = false;
        Application.logMessageReceived += OnLog;
        EditorSceneManager.OpenScene("Assets/Scenes/CeramicScene.unity");
        EditorApplication.EnterPlaymode();
    }

    static void OnLog(string message, string stackTrace, LogType type)
    {
        if (message.Contains("audio: ") && message.Contains(" checks, "))
        {
            int code = message.Contains(" checks, 0 failed") ? 0 : 1;
            EditorApplication.delayCall += () => EditorApplication.Exit(code);
        }
    }
}
