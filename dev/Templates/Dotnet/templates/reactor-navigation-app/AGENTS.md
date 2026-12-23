# Working on this app

This is a WinUI 3 app built with
[Microsoft.UI.Reactor](https://github.com/microsoft/microsoft-ui-reactor) and the
[Windows App SDK](https://learn.microsoft.com/windows/apps/windows-app-sdk/).
The UI is declared in **pure C# — there is no XAML in this project**, so don't
add `.xaml` files or convert components to XAML.

## Use the WinApp CLI

The [WinApp CLI](https://github.com/microsoft/WinAppCli) handles the
Windows-specific parts of app development. Install or update it with (0.9.0 or
later):

```powershell
winget install Microsoft.winappcli --source winget
```

A sample of the commands it provides:

| Command | Use it to |
|---------|-----------|
| `winapp run` | Build and launch the app, with package identity if it is packaged |
| `winapp find-ui "<query>" --source reactor` | Find a working Reactor code example before writing a component from scratch |
| `winapp ask "<question>"` | Search Microsoft Learn and WinUI samples for how a Windows feature works. Sends the question to Microsoft Learn |
| `winapp find-api "<name>"` | Check that a Windows type or member exists in this project before using it |
| `winapp ui inspect -a <app>` | Inspect the running app's UI element tree |
| `winapp ui invoke\|set-value\|send-keys` | Drive the UI to verify a change works |
| `winapp ui screenshot -a <app>` | Capture the window as a PNG |
| `winapp devtools` | Read live properties, component state, logs, and the C# line behind an element |
| `winapp perf` | Record and analyze slow layout, scrolling, or navigation |
| `winapp manifest` | Create and modify `Package.appxmanifest` |
| `winapp package` / `winapp sign` | Build and code-sign an MSIX for distribution |
| `winapp cert` | Create a development signing certificate |

Prefer these over hand-rolled scripts for packaging, signing, and UI verification.

## Development workflow

1. From the project directory, run `dotnet build` and fix any build errors. For
   an unknown type or member (`CS0117`, `CS0246`, or `CS1061`), look it up
   with `winapp find-api` instead of guessing another name.
2. Launch with `winapp run --detach`. It prints the app's PID and leaves the
   app running with DevTools attached. Use the PID as `<app>` below.
3. Run `winapp ui inspect -a <app> --interactive`. Use the reported selectors with
   `winapp ui invoke` or `winapp ui set-value` to exercise the changed UI,
   then inspect again to confirm the expected result. For visual changes,
   capture a screenshot with `winapp ui screenshot -a <app> -o screenshot.png`.
4. If the UI is wrong, check the running app before editing code. Find the
   element with `winapp devtools search "<text>"`, then use
   `winapp devtools get-property <selector>` for its values and where they come
   from, `winapp devtools get-source <selector>` for its C# call site, or
   `winapp devtools get-state <selector>` for its component's props and hooks.
   `winapp devtools logs` shows render errors.
5. If the app is slow, measure before changing code:

   ```powershell
   winapp run --profile <empty-folder> --profile-duration-sec 300 --detach   # prints a capture ID
   # use the app, then:
   winapp perf stop <capture-id>
   winapp perf analyze <empty-folder>
   ```

Launching and driving the app can take focus from the user. If they want to keep
working undisturbed, add `--on sandbox` to the `run`, `ui`, and `devtools`
commands above to use Windows Sandbox. Also add `--devtools on` to `run`, and
`-a <app>` to each `devtools` command. Profiling isn't supported there. If
Windows Sandbox isn't set up, tell the user rather than enabling it yourself.

The user can leave comments on elements from the DevTools toolbar in the app.
When asked to address them, read them with `winapp devtools comments list`.

## Discovering commands

The list above is only a sample. Every command documents itself — check the
help before guessing at syntax:

```powershell
winapp --help
winapp <command> --help
winapp --cli-schema      # full command tree as JSON, for tooling
```

## WinUI skills

The [WinUI plugin](https://github.com/microsoft/WinAppCli/tree/main/plugins/winui)
provides skills for design, development, UI testing, and packaging.
Install it for GitHub Copilot CLI with:

```powershell
copilot plugin marketplace add microsoft/WinAppCli
copilot plugin install winui@winappcli
```

For Claude Code or Codex, follow the
[installation instructions](https://github.com/microsoft/WinAppCli#-using-with-ai-coding-agents).

Apply skill guidance without introducing XAML; keep the UI in pure C#.
