- [1. MSIX Manifest Specification](#1-msix-manifest-specification)
- [2. windows.scheduledTask](#2-windowsscheduledtask)
  - [2.1. Overview](#21-overview)
- [3. Schema](#3-schema)
  - [3.1. Examples](#31-examples)
    - [3.1.1. Example 1](#311-example-1)
    - [3.1.2. Example 2](#312-example-2)
    - [3.1.3. Example 3](#313-example-3)
  - [3.2. Details](#32-details)
    - [3.2.1. `scheduled-task` namespace](#321-scheduled-task-namespace)
    - [3.2.2. `windows.scheduledTask` extension category](#322-windowsscheduledtask-extension-category)
    - [3.2.3. `<scheduled-task:Extension>`](#323-scheduled-taskextension)
    - [3.2.4. `scheduled-task:Name`](#324-scheduled-taskname)
    - [3.2.5. Extension activation attributes](#325-extension-activation-attributes)
      - [3.2.5.1. Executable, parameters, and working directory](#3251-executable-parameters-and-working-directory)
      - [3.2.5.2. Runtime behavior and trust level](#3252-runtime-behavior-and-trust-level)
      - [3.2.5.3. Supported runtime and trust combinations](#3253-supported-runtime-and-trust-combinations)
    - [3.2.6. `<scheduled-task:ScheduledTask>`](#326-scheduled-taskscheduledtask)
    - [3.2.7. `<scheduled-task:RegistrationInfo>`](#327-scheduled-taskregistrationinfo)
      - [3.2.7.1. System-managed registration metadata](#3271-system-managed-registration-metadata)
    - [3.2.8. `<scheduled-task:Triggers>`](#328-scheduled-tasktriggers)
    - [3.2.9. Common trigger elements](#329-common-trigger-elements)
    - [3.2.10. `<scheduled-task:BootTrigger>`](#3210-scheduled-taskboottrigger)
    - [3.2.11. `<scheduled-task:LogonTrigger>`](#3211-scheduled-tasklogontrigger)
    - [3.2.12. `<scheduled-task:TimeTrigger>`](#3212-scheduled-tasktimetrigger)
    - [3.2.13. `<scheduled-task:IdleTrigger>`](#3213-scheduled-taskidletrigger)
    - [3.2.14. `<scheduled-task:SessionStateChangeTrigger>`](#3214-scheduled-tasksessionstatechangetrigger)
    - [3.2.15. `<scheduled-task:CalendarTrigger>`](#3215-scheduled-taskcalendartrigger)
    - [3.2.16. `<scheduled-task:Settings>`](#3216-scheduled-tasksettings)
      - [3.2.16.1. Priority values](#32161-priority-values)
- [4. General Commentary](#4-general-commentary)
  - [4.1. Scheduled Task Features Not Supported](#41-scheduled-task-features-not-supported)
  - [4.2. Value Validation](#42-value-validation)
  - [4.3. Semantic Validation](#43-semantic-validation)
  - [4.4. Task Scheduler Reference](#44-task-scheduler-reference)
- [5. OPENISSUES](#5-openissues)

# 1. MSIX Manifest Specification

<br>

# 2. windows.scheduledTask
| Document                  | URL                                     |
|---------------------------|-----------------------------------------|
| GitHub Issue or Work Item | [Scheduled Tasks (#6415)](https://github.com/microsoft/WindowsAppSDK/issues/6415) |
| Functional Specification  | N/A |
| Design Specification      | N/A |
| API Specification         | N/A — this request specifies the manifest schema |

## 2.1. Overview
The `windows.scheduledTask` extension lets a package declare that Windows Task Scheduler should run
one of the package's executables on a recurring or event-driven schedule.
This is the classic "my MSIX app needs to do background work" case: logon agents, periodic
synchronization, idle-time maintenance, or calendar-driven clean-up.

Today, a package that needs a scheduled task must ship setup code that calls the Task Scheduler 2.0
COM API (`ITaskService`, `ITaskFolder::RegisterTaskDefinition`) on first run, undo that registration
on uninstall, and keep the task's lifetime in lockstep with the package. That code is easy to get
wrong and is a common source of orphaned tasks that outlive the package. With this extension the
manifest *is* the task definition, and Windows owns the task's lifetime.

Scenarios enabled end to end include:

* **Logon agent** — a backup agent that starts two minutes after the user signs in (`LogonTrigger`
  with `Delay` set to `PT2M`). See [Example 1](#311-example-1).
* **Periodic work gated on device conditions** — an uploader that runs every hour, but only when the
  device is on AC power and a network is available (`CalendarTrigger` with `Repetition`,
  `DisallowStartIfOnBatteries`, and `RunOnlyIfNetworkAvailable`). See [Example 2](#312-example-2).
* **Idle-time work** — an indexer that runs when the device is idle and stops when the user
  returns (`IdleTrigger` plus `IdleSettings/StopOnIdleEnd`).
* **Calendar-driven maintenance** — recurring maintenance scheduled with
  `CalendarTrigger/ScheduleByMonthDayOfWeek`. See [Example 3](#313-example-3).

Each scenario is expressed declaratively, using the vocabulary developers already know from the
[Task Scheduler 2.0 XML
schema](https://learn.microsoft.com/windows/win32/taskschd/task-scheduler-schema).

**Business justification.** The declarative model is what makes the feature valuable for
packaging. Windows deployment registers the task when the package is registered and removes it when
the package is removed, so install and uninstall stay symmetric and the package's own code never
has to call Task Scheduler. Sideloaded apps, Microsoft Store apps, MDM-deployed apps, and enterprise
line-of-business packages all get the same behavior without extra code, and removing the package
leaves nothing behind under `\Microsoft\Windows\MSIX\` in Task Scheduler.

| Question | Answer |
|----|----|
| Which components will use the proposed manifest information? | <ul><li>**Manifest schema validation** uses the new XSD and the new category value in `AppxManifestTypes.xsd` wherever `AppxManifest.xml` is validated against the published manifest schemas.</li><li>**The Packaging API** performs [Semantic Validation](#43-semantic-validation) of the scheduled task declarations.</li><li>**Windows deployment (the MSIX deployment stack)** registers a corresponding task with Task Scheduler (through the existing Task Scheduler 2.0 COM API: `ITaskService`, `ITaskDefinition`, `ITaskFolder::RegisterTaskDefinition`) when the package is registered for a user, and deletes the task (`ITaskFolder::DeleteTask`) when the package is removed.</li><li>**Task Scheduler** owns and runs the registered task. After registration, Task Scheduler's own task store is the authoritative record of the task. The manifest isn't consulted at run time, and Windows doesn't keep a separate copy of the parsed task data.</li></ul> |
| On which platform(s) will this feature be supported? | Starting with OS version `10.0.26100.0`, the extension supports `Windows.Desktop` (including Windows IoT Enterprise) and Windows Server wherever MSIX deployment is supported. Windows uses Task Scheduler 2.0 to register and run the tasks. |
| Is this feature associated with a new API? | No. The feature is a new manifest extension that consumes the existing, public [Task Scheduler 2.0](https://learn.microsoft.com/windows/win32/taskschd/task-scheduler-start-page) COM API (`ITaskService`, `ITaskDefinition`, `ITaskFolder::RegisterTaskDefinition`, `ITaskFolder::DeleteTask`). No new WinRT or Win32 API is introduced. |

<br>

# 3. Schema
This request adds one new XML namespace and one new package-scope extension category. It reuses the
existing runtime and trust values and preserves existing package-type and capability rules.

* **New namespace.** `http://schemas.microsoft.com/appx/manifest/task`, bound to the
  prefix `scheduled-task`. All new elements, and the new `scheduled-task:Name` attribute, are in this namespace.
* **New extension category.** `windows.scheduledTask`, registered in `AppxManifestTypes.xsd` as a
  new package-scope extension category (see the snippet at the end of this section).
* **`<scheduled-task:Extension>`** is a *package-scope* extension. It's a child of
  `<Package>/<Extensions>` and a member of the `f:ExtensionChoice` substitution group. Main,
  Optional, and Framework packages can declare it. Resource packages can't declare
  `<Package>/<Extensions>` and therefore can't declare scheduled tasks. Each
  `<scheduled-task:Extension>` declares exactly one task.
  Its attributes are:
  * `Category` (required): must be `windows.scheduledTask`.
  * `scheduled-task:Name` (required): the Task Scheduler task name. It must be 1 to 64 characters
    long, match `[A-Za-z0-9]([A-Za-z0-9._-]*[A-Za-z0-9])?`, and be unique within the package,
    ignoring case.
  * `Executable` (required): the package-relative path of the executable the task runs.
  * `RuntimeBehavior` (required): `packagedClassicApp` (Centennial) or `win32App`
    (Win32 a la carte). UWP apps (`windowsApp`) aren't supported.
  * `TrustLevel` (optional): `appContainer` (default) or `mediumIL`. The supported
    [runtime and trust combinations](#3253-supported-runtime-and-trust-combinations) are subject to
    existing package capability rules.
    For each of `RuntimeBehavior` and `TrustLevel` independently, Windows uses the `uap18`
    attribute if present, otherwise the `uap10` attribute.
  * All other [extension activation attributes](#325-extension-activation-attributes) retain their
    existing namespaces, including `uap10:HostId`, `uap10:Parameters`, `uap11:Parameters`, and
    `uap11:CurrentDirectoryPath`. Neither `EntryPoint` nor `StartPage` is allowed in any
    namespace. The extension inherits nothing from an `<Application>`.
* **`<scheduled-task:ScheduledTask>`** is required, exactly once per extension. It holds up to three optional
  children: `<scheduled-task:RegistrationInfo>`, `<scheduled-task:Triggers>`, and `<scheduled-task:Settings>`. A task with no
  triggers is valid; it can only be started on demand.
* **`<scheduled-task:RegistrationInfo>`** accepts only `Description` and `Documentation`.
  Task Scheduler sets `URI` to the task path supplied by Windows deployment. Windows deployment
  sets `Author`, `Date`, `Source`, `Version`, and `SecurityDescriptor`.
* **`<scheduled-task:Triggers>`** is a choice over the six supported trigger types (`BootTrigger`,
  `LogonTrigger`, `TimeTrigger`, `IdleTrigger`, `SessionStateChangeTrigger`, and
  `CalendarTrigger`), repeated up to 48 times, which is the
  documented Task Scheduler limit. Every trigger shares the common Task Scheduler trigger elements
  (`Enabled`, `StartBoundary`, `EndBoundary`, `Repetition`, and `ExecutionTimeLimit`).
  `TimeTrigger` and `CalendarTrigger` require `StartBoundary`, and `SessionStateChangeTrigger`
  requires `StateChange`. Windows deployment includes `BootTrigger` in the task definition only
  when the package is registered for `LocalSystem` (Open issue 3).
  `Repetition` specifies how often to run the task (`Interval`), how long to repeat it
  (`Duration`), and whether to stop a running instance at the end (`StopAtDurationEnd`).
  `CalendarTrigger` selects exactly one of `ScheduleByDay`, `ScheduleByWeek`, `ScheduleByMonth`, or
  `ScheduleByMonthDayOfWeek`.
* **`<scheduled-task:Settings>`** supports these Task Scheduler 2.0 settings: `AllowStartOnDemand`,
  `RestartOnFailure` (`Interval` and `Count`), `MultipleInstancesPolicy`,
  `DisallowStartIfOnBatteries`, `StopIfGoingOnBatteries`, `StartWhenAvailable`,
  `RunOnlyIfNetworkAvailable`, `WakeToRun`, `Enabled`, `Hidden`,
  `IdleSettings` (`StopOnIdleEnd` and `RestartOnIdle`), `NetworkSettings` (`Name` and `Id`),
  `ExecutionTimeLimit`, `Priority` (`2` to `10` or a [named priority](#32161-priority-values)),
  `RunOnlyIfIdle`, `UseUnifiedSchedulingEngine`, `DisallowStartOnRemoteAppSession`,
  `MaintenanceSettings` (`Period`, `Deadline`, and `Exclusive`), and `Volatile`.

Inside `<scheduled-task:ScheduledTask>`, element names, nesting, and value formats (`xs:duration`,
`xs:dateTime`) mirror the Task Scheduler 2.0 task XML, except that every element is in the `scheduled-task`
namespace. Developers who know Task Scheduler XML can therefore reuse their existing
`<RegistrationInfo>`, `<Triggers>`, and `<Settings>` content, within the restrictions described in
[Details](#32-details). Child elements may appear in any order; XML attribute order is immaterial.
Every value is limited to what Task Scheduler itself accepts; see [Value Validation](#42-value-validation).

**How Windows uses the information.**

1. **Manifest validation.** The XSD enforces the structure, value formats, and ranges described in
   [Details](#32-details) and [Value Validation](#42-value-validation). The Packaging API checks the
   rules the XSD can't express during [Semantic Validation](#43-semantic-validation).
2. **Registration.** Staging a package on the device has no effect on scheduled tasks. When the
   package is registered for a user, Windows deployment creates each missing task and updates
   each existing task to match the manifest. The task definition includes the action that
   launches the declared executable, the applicable triggers, and the declared settings. Windows sets
   [`Compatibility`](https://learn.microsoft.com/windows/win32/api/taskschd/nf-taskschd-itasksettings-put_compatibility)
   to `TASK_COMPATIBILITY_V2_4` (task XML version 1.6) for every task and registers it at
   `\Microsoft\Windows\MSIX\<UserSID>\<PackageFamilyName>\<scheduled-task:Name>`, where `<UserSID>`
   is the SID of the account for which the package is registered. The task runs as that account.
   For `LocalSystem`, `LocalService`, and `NetworkService`, Windows uses
   [`TASK_LOGON_SERVICE_ACCOUNT`](https://learn.microsoft.com/windows/win32/api/taskschd/ne-taskschd-task_logon_type).
   For all other accounts, Windows uses `TASK_LOGON_INTERACTIVE_TOKEN`, so the task runs only
   while that user is signed in. Windows includes a declared `BootTrigger` only for `LocalSystem`.
   For every other account, including `LocalService` and `NetworkService`, Windows ignores
   `BootTrigger` and keeps the task's other triggers.
   Windows sets the run level to `TASK_RUNLEVEL_LUA` and sets `UserId` on `LogonTrigger` and
   `SessionStateChangeTrigger` to the registered account's SID. The manifest cannot override these
   values. Including the SID in the path gives each user a separate task for the same package
   on a shared device. All of a user's tasks can be removed
   together when that user's profile is deleted. The `\Microsoft\Windows\MSIX` folder is used
   because standard users can read, but not create or modify, task folders under
   `\Microsoft\Windows`. Only Windows deployment (or an administrator) can create, replace, or
   delete these task definitions, so other processes can't pre-create the folder or plant tasks
   that impersonate a package's tasks.
3. **Update.** When a new version of the package is registered for a user, Windows deployment
   compares the `scheduled-task:Name` values declared by the old and new versions, ignoring case.
   The name is the task's identity; there is no rename. A task whose name appears only in the old
   version is deleted. A task whose name appears only in the new version is registered as a new
   task, even if all its other properties match a deleted task. For names in both versions,
   Windows applies the new definition using the same registration rules.
4. **Removal.** Deregistering the package for a user deletes that user's tasks for the package
   and any task folders left empty.
   Other users' tasks for the same package are unaffected.
5. **Repair and reset.** Repair re-registers the package for the user, creating missing tasks
   and updating existing tasks to match the manifest. Reset removes the package for the user
   and adds it again, deleting the user's existing tasks for the package and creating new ones
   as on first registration.
6. **Run time.** Task Scheduler uses the registered task definition for both scheduled and
   on-demand runs. The task action uses Windows package activation rather than launching the
   executable directly. Windows checks the [package status](https://devblogs.microsoft.com/insidemsix/package-status/)
   at each activation and blocks the launch if the package is disabled, undergoing servicing,
   or otherwise unusable. These conditions don't unregister the task or change its enabled state.
   Users can disable scheduled tasks registered for their account, even when `Hidden` is `true`.
   If a user disables a task, it stays disabled until the user re-enables it or the package is
   next registered or deregistered for that user. Windows doesn't distinguish a user-disabled
   task from one disabled by the previous manifest. Every registration applies the current
   manifest's `Settings/Enabled` value (default `true`).

The new category is registered with a small addition to `AppxManifestTypes.xsd`, which ships in the
Windows SDK. The new simple type uses the shared extension-category pattern:

```xml
<xs:simpleType name="ST_ExtensionCategory_ScheduledTask">
  <xs:restriction base="xs:string">
    <!-- Package Extensions -->
    <xs:enumeration value="windows.scheduledTask"/>
  </xs:restriction>
</xs:simpleType>
```

The `<!-- Package Extensions -->` banner follows the newer `ST_ExtensionCategory_*` types. The
shared `f:ExtensionChoice` group is used by package-scope and application-scope extension containers, so
semantic validation must reject this category under `<Application>/<Extensions>`. Only one value is
defined, and future revisions can add values without renaming the type.

## 3.1. Examples
Example 1 is a complete manifest. Examples 2 and 3 show only the `<scheduled-task:Extension>` element.
Each goes inside `<Package>/<Extensions>` of a manifest like Example 1, which declares the
`scheduled-task`, `uap10`, `uap11`, and `uap18` namespace prefixes.

### 3.1.1. Example 1
A backup agent runs two minutes after the user signs in. It specifies `uap10:RuntimeBehavior`
and `uap18:TrustLevel` independently. The named priority `belowNormal` corresponds to Task
Scheduler's default priority (`7`).

```xml
<?xml version="1.0" encoding="utf-8"?>
<Package
    xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10"
    xmlns:uap10="http://schemas.microsoft.com/appx/manifest/uap/windows10/10"
    xmlns:uap11="http://schemas.microsoft.com/appx/manifest/uap/windows10/11"
    xmlns:uap18="http://schemas.microsoft.com/appx/manifest/uap/windows10/18"
    xmlns:rescap="http://schemas.microsoft.com/appx/manifest/foundation/windows10/restrictedcapabilities"
    xmlns:scheduled-task="http://schemas.microsoft.com/appx/manifest/task"
    IgnorableNamespaces="uap10 uap11 uap18 rescap scheduled-task">

  <Identity Name="Contoso.BackupAgent"
            ProcessorArchitecture="x64"
            Publisher="CN=Contoso"
            Version="1.0.0.0"/>

  <Properties>
    <DisplayName>Contoso Backup Agent</DisplayName>
    <PublisherDisplayName>Contoso</PublisherDisplayName>
    <Logo>Assets\Logo.png</Logo>
  </Properties>

  <Dependencies>
    <TargetDeviceFamily Name="Windows.Desktop"
                        MinVersion="10.0.26100.0"
                        MaxVersionTested="10.0.26100.0"/>
  </Dependencies>

  <Resources>
    <Resource Language="en-US"/>
  </Resources>

  <Capabilities>
    <rescap:Capability Name="runFullTrust"/>
  </Capabilities>

  <Extensions>
    <scheduled-task:Extension Category="windows.scheduledTask"
                    Executable="bin\BackupAgent.exe"
                    uap10:Parameters="--mode=logon"
                    uap11:CurrentDirectoryPath="bin"
                    uap10:RuntimeBehavior="packagedClassicApp"
                    uap18:TrustLevel="mediumIL"
                    scheduled-task:Name="BackupAgent-Logon">
      <scheduled-task:ScheduledTask>
        <scheduled-task:Triggers>
          <scheduled-task:LogonTrigger>
            <scheduled-task:Enabled>true</scheduled-task:Enabled>
            <scheduled-task:Delay>PT2M</scheduled-task:Delay>
          </scheduled-task:LogonTrigger>
        </scheduled-task:Triggers>
        <scheduled-task:Settings>
          <scheduled-task:Priority>belowNormal</scheduled-task:Priority>
          <scheduled-task:StartWhenAvailable>true</scheduled-task:StartWhenAvailable>
        </scheduled-task:Settings>
      </scheduled-task:ScheduledTask>
    </scheduled-task:Extension>
  </Extensions>

</Package>
```

### 3.1.2. Example 2
An uploader runs every hour, all day, every day, but only when the device is on AC power and a
network is available. A `CalendarTrigger` with `ScheduleByDay` fires once a day at the
`StartBoundary` time, and its `Repetition` re-runs the task every hour for the rest of that day. If
the device switches to battery power, the running instance is stopped.

```xml
<scheduled-task:Extension Category="windows.scheduledTask"
                Executable="bin\BackupAgent.exe"
                uap11:Parameters="--mode=upload"
                uap10:RuntimeBehavior="packagedClassicApp"
                uap10:TrustLevel="mediumIL"
                scheduled-task:Name="BackupAgent-HourlyUpload">
  <scheduled-task:ScheduledTask>
    <scheduled-task:RegistrationInfo>
      <scheduled-task:Description>Uploads pending backup data every hour.</scheduled-task:Description>
    </scheduled-task:RegistrationInfo>
    <scheduled-task:Triggers>
      <scheduled-task:CalendarTrigger>
        <scheduled-task:StartBoundary>2026-01-01T00:00:00</scheduled-task:StartBoundary>
        <scheduled-task:Repetition>
          <scheduled-task:Interval>PT1H</scheduled-task:Interval>
          <scheduled-task:Duration>P1D</scheduled-task:Duration>
        </scheduled-task:Repetition>
        <scheduled-task:ScheduleByDay>
          <scheduled-task:DaysInterval>1</scheduled-task:DaysInterval>
        </scheduled-task:ScheduleByDay>
      </scheduled-task:CalendarTrigger>
    </scheduled-task:Triggers>
    <scheduled-task:Settings>
      <scheduled-task:DisallowStartIfOnBatteries>true</scheduled-task:DisallowStartIfOnBatteries>
      <scheduled-task:StopIfGoingOnBatteries>true</scheduled-task:StopIfGoingOnBatteries>
      <scheduled-task:StartWhenAvailable>true</scheduled-task:StartWhenAvailable>
      <scheduled-task:RunOnlyIfNetworkAvailable>true</scheduled-task:RunOnlyIfNetworkAvailable>
      <scheduled-task:ExecutionTimeLimit>PT30M</scheduled-task:ExecutionTimeLimit>
    </scheduled-task:Settings>
  </scheduled-task:ScheduledTask>
</scheduled-task:Extension>
```

### 3.1.3. Example 3
Monthly maintenance compacts the backup catalog on the last Sunday of every month, starting at
3:00 AM plus a random delay of up to 30 minutes. The task runs only when the device is idle. It
stops if the user returns, and restarts when the device becomes idle again. Neither namespace
specifies `TrustLevel`, so the task runs in an AppContainer.

```xml
<scheduled-task:Extension Category="windows.scheduledTask"
                Executable="bin\BackupAgent.exe"
                uap11:Parameters="--mode=maintenance"
                uap18:RuntimeBehavior="packagedClassicApp"
                scheduled-task:Name="BackupAgent-MonthlyMaintenance">
  <scheduled-task:ScheduledTask>
    <scheduled-task:RegistrationInfo>
      <scheduled-task:Description>Compacts the backup catalog once a month.</scheduled-task:Description>
    </scheduled-task:RegistrationInfo>
    <scheduled-task:Triggers>
      <scheduled-task:CalendarTrigger>
        <scheduled-task:StartBoundary>2026-01-01T03:00:00</scheduled-task:StartBoundary>
        <scheduled-task:RandomDelay>PT30M</scheduled-task:RandomDelay>
        <scheduled-task:ScheduleByMonthDayOfWeek>
          <scheduled-task:Weeks>
            <scheduled-task:Week>Last</scheduled-task:Week>
          </scheduled-task:Weeks>
          <scheduled-task:DaysOfWeek>
            <scheduled-task:Sunday/>
          </scheduled-task:DaysOfWeek>
          <scheduled-task:Months>
            <scheduled-task:January/>
            <scheduled-task:February/>
            <scheduled-task:March/>
            <scheduled-task:April/>
            <scheduled-task:May/>
            <scheduled-task:June/>
            <scheduled-task:July/>
            <scheduled-task:August/>
            <scheduled-task:September/>
            <scheduled-task:October/>
            <scheduled-task:November/>
            <scheduled-task:December/>
          </scheduled-task:Months>
        </scheduled-task:ScheduleByMonthDayOfWeek>
      </scheduled-task:CalendarTrigger>
    </scheduled-task:Triggers>
    <scheduled-task:Settings>
      <scheduled-task:StartWhenAvailable>true</scheduled-task:StartWhenAvailable>
      <scheduled-task:IdleSettings>
        <scheduled-task:StopOnIdleEnd>true</scheduled-task:StopOnIdleEnd>
        <scheduled-task:RestartOnIdle>true</scheduled-task:RestartOnIdle>
      </scheduled-task:IdleSettings>
      <scheduled-task:ExecutionTimeLimit>PT2H</scheduled-task:ExecutionTimeLimit>
      <scheduled-task:Priority>8</scheduled-task:Priority>
      <scheduled-task:RunOnlyIfIdle>true</scheduled-task:RunOnlyIfIdle>
    </scheduled-task:Settings>
  </scheduled-task:ScheduledTask>
</scheduled-task:Extension>
```

## 3.2. Details
Each item added to the manifest is described below. Elements inside `<scheduled-task:ScheduledTask>` reuse the
names, nesting, and value formats of the [Task Scheduler
schema](https://learn.microsoft.com/windows/win32/taskschd/task-scheduler-schema-elements); the Task
Scheduler type that each item mirrors is linked from its table. "Open issue N" refers to the
numbered list in [OPENISSUES](#5-openissues).

### 3.2.1. `scheduled-task` namespace

| Question | Answer |
|----|----|
| Type of item | New XML namespace (a new manifest schema file). |
| Name of the item | `http://schemas.microsoft.com/appx/manifest/task`, bound to the prefix `scheduled-task`. |
| Parent element | Declared on `<Package>` (`xmlns:scheduled-task="http://schemas.microsoft.com/appx/manifest/task"`). Its elements are used only inside `<Package>/<Extensions>`. |
| Is it required or optional? | Optional. It's needed only by packages that declare a `windows.scheduledTask` extension. |
| Can it be specified multiple times? | It's declared once per manifest, like every other manifest namespace. |
| Are there restrictions on its value? | The namespace URI must match exactly. Listing `scheduled-task` in `IgnorableNamespaces` lets Windows ignore the extension if it doesn't recognize the namespace. It doesn't override `MinVersion`: Example 1 requires at least `10.0.26100.0`. |
| Does this item require or exclude other parts of the manifest? | Use the foundation namespace and at least one of `uap10` or `uap18` for the required `RuntimeBehavior`. Other namespaces depend on the [extension activation attributes](#325-extension-activation-attributes) used. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. The namespace doesn't reference payload files. |
| Any other validations or restrictions? | The XSD validates the elements and attributes in this namespace. The Packaging API enforces the additional rules described in [Semantic Validation](#43-semantic-validation). |
| How likely do you expect additional changes for this item in the future? | Low. The standard manifest [extensibility and versioning rules](#extensibility) apply. |

### 3.2.2. `windows.scheduledTask` extension category

| Question | Answer |
|----|----|
| Type of item | New extension category value: a new `ST_ExtensionCategory_ScheduledTask` simple type in `AppxManifestTypes.xsd`. |
| Name of the item | `windows.scheduledTask` |
| Parent element | The `Category` attribute of `<scheduled-task:Extension>`. This is a **package-scope** extension (`<Package>/<Extensions>`). |
| Is it required or optional? | Required on every `<scheduled-task:Extension>`; it's the only allowed value. |
| Can it be specified multiple times? | Yes. A package can contain multiple `<scheduled-task:Extension Category="windows.scheduledTask">` elements; each declares a separate task with its own unique `scheduled-task:Name`. Whether to limit the number of tasks per package is Open issue 2. |
| Are there restrictions on its value? | Exactly `windows.scheduledTask`. |
| Does this item require or exclude other parts of the manifest? | It's valid only on `<scheduled-task:Extension>` under `<Package>/<Extensions>`. Application-scope placement isn't supported. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | None. |
| How likely do you expect additional changes for this item in the future? | Low. |

### 3.2.3. `<scheduled-task:Extension>`

| Question | Answer |
|----|----|
| Type of item | New element (package-scope extension). |
| Name of the item | `<scheduled-task:Extension>` |
| Parent element | `<Package>/<Extensions>`. It's a member of the shared `f:ExtensionChoice` substitution group. **Package-scope** extension. |
| Is it required or optional? | Optional. If it's absent, no scheduled task is registered for the package. |
| Can it be specified multiple times? | Yes. A `<Package>` can contain multiple `<scheduled-task:Extension>` elements, and each declares one task. The `scheduled-task:Name` value must be unique across all `<scheduled-task:Extension>` elements in the package. |
| Are there restrictions on its value? | <ul><li>`Category` must be `windows.scheduledTask`.</li><li>`scheduled-task:Name`, `Executable`, and `RuntimeBehavior` (`uap18` or `uap10`) are required. Neither `EntryPoint` nor `StartPage` is allowed.</li><li>It must contain exactly one `<scheduled-task:ScheduledTask>` child.</li></ul> |
| Does this item require or exclude other parts of the manifest? | An effective `TrustLevel` of `mediumIL` requires the `runFullTrust` restricted capability under existing [package capability rules](#43-semantic-validation). |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | No new requirement. The extension adds no payload file references other than the `Executable` it launches, which is an ordinary package executable and follows existing packaging rules. The manifest data is consumed by Windows deployment at registration time. No new exempt-list entries are needed. |
| Any other validations or restrictions? | <ul><li>Each extension becomes one task per user at `\Microsoft\Windows\MSIX\<UserSID>\<PackageFamilyName>\<scheduled-task:Name>`, running as the user the package is registered for.</li><li>Only Main, Optional, and Framework packages can declare this extension. A Bundle is a distribution container; each package inside it follows these rules.</li></ul> |
| How likely do you expect additional changes for this item in the future? | Low. |

### 3.2.4. `scheduled-task:Name`

| Question | Answer |
|----|----|
| Type of item | New attribute. Its value becomes the Task Scheduler task name: Windows deployment passes it as the last segment of the `path` argument of [`ITaskFolder::RegisterTaskDefinition`](https://learn.microsoft.com/windows/win32/api/taskschd/nf-taskschd-itaskfolder-registertaskdefinition), and Task Scheduler reports it as [`IRegisteredTask::get_Name`](https://learn.microsoft.com/windows/win32/api/taskschd/nf-taskschd-iregisteredtask-get_name). A Task Scheduler task definition has no separate name or ID property. |
| Name of the item | `scheduled-task:Name` |
| Parent element | `<scheduled-task:Extension>` |
| Is it required or optional? | Required. |
| Can it be specified multiple times? | Once per `<scheduled-task:Extension>`. The Packaging API compares task names case-insensitively across the entire package. For example, `Backup` and `backup` are duplicates. See [Semantic Validation](#43-semantic-validation). |
| Are there restrictions on its value? | <ul><li>The name must be 1 to 64 characters long.</li><li>It must match `[A-Za-z0-9]([A-Za-z0-9._-]*[A-Za-z0-9])?`: ASCII letters and digits, with `.`, `_`, and `-` allowed only between them.</li><li>It's used directly as the Task Scheduler task name (the last segment of the task path), so it must be a filesystem-safe identifier.</li></ul> |
| Does this item require or exclude other parts of the manifest? | No. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | The task is registered at `\Microsoft\Windows\MSIX\<UserSID>\<PackageFamilyName>\<scheduled-task:Name>`, so the value only needs to be unique within the package; Windows adds the user and package family segments. The name identifies the task across package updates; changing it deletes the old task and registers a new one. See the Update step in [Schema](#3-schema). |
| How likely do you expect additional changes for this item in the future? | Low. |

### 3.2.5. Extension activation attributes

`<scheduled-task:Extension>` accepts the existing extension activation attributes in their
original namespaces, except for `EntryPoint` (including `uap18:EntryPoint`) and `StartPage`.
The following declarations apply to the extension itself, not its `<scheduled-task:ScheduledTask>`
child.

| Schema declaration | Attributes on `<scheduled-task:Extension>` |
|----|----|
| Unqualified attributes from `t:ExtensionBaseAttributes`, using their existing types | `Executable` (required), `RuntimeType`, `ResourceGroup`. Omit `EntryPoint` and `StartPage` from this extension's declaration. |
| `uap10:TrustLevelGroup` | `uap10:RuntimeBehavior`, `uap10:TrustLevel`, `uap10:HostId`, `uap10:Parameters`, and the group's existing compatibility attributes |
| `uap11:ManganeseExtensionAttributesGroup` | `uap11:Id`, `uap11:Subsystem`, `uap11:SupportsMultipleInstances`, `uap11:ResourceGroup`, `uap11:CurrentDirectoryPath`, `uap11:Parameters`, `desktop7:CompatMode`, `desktop7:Scope` |
| Existing global attribute references | `desktop11:AppLifecycleBehavior`, `uap18:RuntimeBehavior`, `uap18:TrustLevel` |

`uap11:Id` identifies the extension. It doesn't replace the required `scheduled-task:Name`
or determine the task's name in Task Scheduler.

#### 3.2.5.1. Executable, parameters, and working directory

| Question | Answer |
|----|----|
| Type of item | Reuse of existing extension attributes on a new element. No new attribute is defined. |
| Name of the item | `Executable`, `uap10:Parameters`, `uap11:Parameters`, `uap11:CurrentDirectoryPath` |
| Parent element | `<scheduled-task:Extension>` |
| Is it required or optional? | `Executable` is required. Both forms of `Parameters` and `uap11:CurrentDirectoryPath` are optional. Without parameters, the executable runs with no command-line arguments. Without a working directory, the existing default for packaged processes applies. |
| Can it be specified multiple times? | Each attribute at most once per `<scheduled-task:Extension>`. A package can declare multiple tasks with different executables or parameters. |
| Are there restrictions on its value? | Existing rules apply: `Executable` is a package-relative path to an executable in the declaring package, `Parameters` is the command line passed to it, and `uap11:CurrentDirectoryPath` is the working directory. |
| Does this item require or exclude other parts of the manifest? | These attributes replace Task Scheduler's `<Actions>/<Exec>` element (`Command`, `Arguments`, and `WorkingDirectory`). `<Actions>` can't be declared in the manifest. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | No. `Executable` refers to an ordinary package executable that follows existing packaging rules; it doesn't need to be exempt from encryption. |
| Any other validations or restrictions? | Existing activation rules apply. The extension doesn't introduce unqualified `Parameters` or `CurrentDirectoryPath` attributes. |
| How likely do you expect additional changes for this item in the future? | Low. |

#### 3.2.5.2. Runtime behavior and trust level

| Question | Answer |
|----|----|
| Type of item | Existing attributes from `uap10:TrustLevelGroup` and the `uap18` namespace. |
| Name of the item | `uap10:RuntimeBehavior`, `uap18:RuntimeBehavior`, `uap10:TrustLevel`, `uap18:TrustLevel` |
| Parent element | `<scheduled-task:Extension>` |
| Is it required or optional? | `RuntimeBehavior` is required in at least one namespace. `TrustLevel` is optional and defaults to `appContainer` if omitted from both namespaces. |
| Can it be specified multiple times? | Each attribute may appear once in each namespace on the same extension. For each attribute independently, `uap18` takes precedence over `uap10`. |
| Are there restrictions on its value? | Only the [runtime and trust combinations](#3253-supported-runtime-and-trust-combinations) below are supported. `windowsApp` (UWP) is rejected. |
| Does this item require or exclude other parts of the manifest? | `mediumIL` requires `runFullTrust`. For an Optional package, its Main package must declare the capability. `appContainer` doesn't require it. See [Semantic Validation](#43-semantic-validation). |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | The Packaging API checks the effective runtime and trust level during [Semantic Validation](#43-semantic-validation). For example, `uap18:TrustLevel="appContainer"` overrides `uap10:TrustLevel="mediumIL"` without overriding `uap10:RuntimeBehavior`. |
| How likely do you expect additional changes for this item in the future? | Low. |

#### 3.2.5.3. Supported runtime and trust combinations

Main, Optional, and Framework packages support the same four combinations, subject to
existing capability rules.
The Windows SDK's `uap10:ST_RuntimeBehavior` spells the Centennial value `packagedClassicApp`,
not `packagedClassApp`. This extension doesn't introduce a new spelling.

| App model | Effective `RuntimeBehavior` | `TrustLevel="appContainer"` (default) | `TrustLevel="mediumIL"` |
|----|----|----|----|
| Centennial | `packagedClassicApp` | Supported | Supported with `runFullTrust` |
| Win32 a la carte | `win32App` | Supported | Supported with `runFullTrust` |

### 3.2.6. `<scheduled-task:ScheduledTask>`

| Question | Answer |
|----|----|
| Type of item | New element. |
| Name of the item | `<scheduled-task:ScheduledTask>` |
| Parent element | `<scheduled-task:Extension>` |
| Is it required or optional? | Required. |
| Can it be specified multiple times? | No. Exactly one per `<scheduled-task:Extension>`. |
| Are there restrictions on its value? | <ul><li>It can contain `<scheduled-task:RegistrationInfo>`, `<scheduled-task:Triggers>`, and `<scheduled-task:Settings>`, each at most once.</li><li>All three children are optional. A task with no triggers is valid and can only be started on demand.</li><li>Task Scheduler's `<Actions>` and `<Principals>` elements aren't accepted (see [General Commentary](#general-commentary)).</li></ul> |
| Does this item require or exclude other parts of the manifest? | No. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | Its content mirrors the Task Scheduler [`<Task>`](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-task-element) element, minus the omitted constructs. See [Extensibility](#extensibility). |
| How likely do you expect additional changes for this item in the future? | Low. |

### 3.2.7. `<scheduled-task:RegistrationInfo>`

| Question | Answer |
|----|----|
| Type of item | New element with two child elements, `<scheduled-task:Description>` and `<scheduled-task:Documentation>`. Supports a subset of Task Scheduler's [registrationInfoType](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-registrationinfotype-complextype). |
| Name of the item | `<scheduled-task:RegistrationInfo>` |
| Parent element | `<scheduled-task:ScheduledTask>` |
| Is it required or optional? | Optional. If it's omitted, the task has no author-supplied description or documentation. |
| Can it be specified multiple times? | No. At most once, and each child at most once. |
| Are there restrictions on its value? | Only `Description` and `Documentation` are accepted. Both are optional strings. |
| Does this item require or exclude other parts of the manifest? | No. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | The manifest can't specify `URI`. Task Scheduler sets it to the path Windows deployment supplies at registration. See [System-managed registration metadata](#3271-system-managed-registration-metadata) for the values Windows deployment supplies. |
| How likely do you expect additional changes for this item in the future? | Low. |

#### 3.2.7.1. System-managed registration metadata

Each time Windows deployment registers or updates a task, it sets the following Task Scheduler
`RegistrationInfo` fields, even if the manifest omits `<scheduled-task:RegistrationInfo>`.

| Field | Value |
|----|----|
| `Date` | The UTC date and time of the task's most recent registration or update. |
| `Version` | The declaring package's version (`Identity/@Version`). |
| `Source` | The declaring package's full name. |
| `Author` | The package's `Properties/PublisherDisplayName`, resolved using the system settings and the profile and language preferences of the user for whom the package is registered. |

For example, if `ms-resource:PublisherDisplayName` resolves to `Contoso Ltd.` for that user,
Windows deployment writes `Contoso Ltd.` to `Author`, not the resource reference.

### 3.2.8. `<scheduled-task:Triggers>`

| Question | Answer |
|----|----|
| Type of item | New element (container). Mirrors Task Scheduler [triggersType](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-triggerstype-complextype). |
| Name of the item | `<scheduled-task:Triggers>` |
| Parent element | `<scheduled-task:ScheduledTask>` |
| Is it required or optional? | Optional. If it's omitted or empty, the task has no triggers and runs only when started on demand (subject to `Settings/AllowStartOnDemand`). |
| Can it be specified multiple times? | `<scheduled-task:Triggers>` itself at most once. It can contain **up to 48** trigger elements (the documented Task Scheduler limit), in any order and any combination. Trigger values don't need to be unique. |
| Are there restrictions on its value? | Only the six trigger elements described below are accepted: `BootTrigger`, `LogonTrigger`, `TimeTrigger`, `IdleTrigger`, `SessionStateChangeTrigger`, and `CalendarTrigger`. `EventTrigger` and `RegistrationTrigger` aren't supported; see [Scheduled Task Features Not Supported](#41-scheduled-task-features-not-supported). |
| Does this item require or exclude other parts of the manifest? | No. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | The standard manifest [extensibility rules](#extensibility) apply. |
| How likely do you expect additional changes for this item in the future? | Low to medium. New trigger types could be added later. |

### 3.2.9. Common trigger elements

Each trigger can specify an `EndBoundary`, the date and time after which that trigger can no
longer start the task. When all of a task's triggers have passed their end boundaries, the
task expires but remains registered. A trigger without an `EndBoundary` prevents task expiration.

| Question | Answer |
|----|----|
| Type of item | New complex type: the base type shared by all trigger elements, and its child elements. Mirrors Task Scheduler [triggerBaseType](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-triggerbasetype-complextype) and [repetitionType](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-repetitiontype-complextype). |
| Name of the item | `<scheduled-task:Enabled>`, `<scheduled-task:StartBoundary>`, `<scheduled-task:EndBoundary>`, `<scheduled-task:Repetition>` (with `<scheduled-task:Interval>`, `<scheduled-task:Duration>`, and `<scheduled-task:StopAtDurationEnd>`), and `<scheduled-task:ExecutionTimeLimit>` |
| Parent element | Each of the six trigger elements. |
| Is it required or optional? | All optional, except that `TimeTrigger` and `CalendarTrigger` require `StartBoundary`. When an element is omitted, Windows deployment doesn't set it, so Task Scheduler's own default applies (for example, `Enabled` defaults to `true`). |
| Can it be specified multiple times? | Each element at most once per trigger. The common and trigger-specific child elements may appear in any order. |
| Are there restrictions on its value? | <ul><li>`Enabled`: `xs:boolean`.</li><li>`StartBoundary` and `EndBoundary`: `xs:dateTime`.</li><li>`Repetition/Interval`: a [duration](#42-value-validation) from `PT1M` to `P31D`.</li><li>`Repetition/Duration`: a duration of at least `PT1M`.</li><li>`Repetition/StopAtDurationEnd`: `xs:boolean`.</li><li>`ExecutionTimeLimit`: a duration; `PT0S` means no limit.</li></ul> |
| Does this item require or exclude other parts of the manifest? | `Repetition` requires `Interval`. `Duration` and `StopAtDurationEnd` are optional. `Count` is valid only under `RestartOnFailure`, not under `Repetition`. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | The Packaging API checks each trigger independently. If both boundaries are present, `EndBoundary` must be later than `StartBoundary`. If `Repetition/Duration` is present, it must be at least as long as `Repetition/Interval`. See [Semantic Validation](#43-semantic-validation). |
| How likely do you expect additional changes for this item in the future? | Low. |

### 3.2.10. `<scheduled-task:BootTrigger>`

| Question | Answer |
|----|----|
| Type of item | New element (trigger). Mirrors Task Scheduler [bootTriggerType](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-boottriggertype-complextype). |
| Name of the item | `<scheduled-task:BootTrigger>` |
| Parent element | `<scheduled-task:Triggers>` |
| Is it required or optional? | Optional. |
| Can it be specified multiple times? | Yes, within the 48-trigger limit of `<scheduled-task:Triggers>`. |
| Are there restrictions on its value? | The common trigger elements, plus an optional `<scheduled-task:Delay>` (a [duration](#42-value-validation)): the time between system startup and the start of the task. |
| Does this item require or exclude other parts of the manifest? | No. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | Windows deployment adds the trigger only if the package is registered for `LocalSystem` (Open issue 3). For every other account, it ignores the trigger and keeps the task's other triggers. If no triggers remain, the task can run only on demand, subject to `Settings/AllowStartOnDemand`. |
| How likely do you expect additional changes for this item in the future? | Low. |

### 3.2.11. `<scheduled-task:LogonTrigger>`

| Question | Answer |
|----|----|
| Type of item | New element (trigger). Mirrors Task Scheduler [logonTriggerType](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-logontriggertype-complextype). |
| Name of the item | `<scheduled-task:LogonTrigger>` |
| Parent element | `<scheduled-task:Triggers>` |
| Is it required or optional? | Optional. |
| Can it be specified multiple times? | Yes, within the 48-trigger limit of `<scheduled-task:Triggers>`. |
| Are there restrictions on its value? | The common trigger elements and an optional `<scheduled-task:Delay>` (a [duration](#42-value-validation)): the time between the registered user's sign-in and the start of the task. Windows sets the trigger's `UserId` to the user for whom the package is registered; the manifest cannot specify it. |
| Does this item require or exclude other parts of the manifest? | No. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | Only the sign-in of the account for which the package is registered can fire this trigger. |
| How likely do you expect additional changes for this item in the future? | Low. |

### 3.2.12. `<scheduled-task:TimeTrigger>`

| Question | Answer |
|----|----|
| Type of item | New element (trigger). Mirrors Task Scheduler [timeTriggerType](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-timetriggertype-complextype). |
| Name of the item | `<scheduled-task:TimeTrigger>` |
| Parent element | `<scheduled-task:Triggers>` |
| Is it required or optional? | Optional. |
| Can it be specified multiple times? | Yes, within the 48-trigger limit of `<scheduled-task:Triggers>`. |
| Are there restrictions on its value? | The common trigger elements, plus an optional `<scheduled-task:RandomDelay>` (a [duration](#42-value-validation)). |
| Does this item require or exclude other parts of the manifest? | `TimeTrigger` **requires** `StartBoundary`, which is the time at which the trigger fires. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | None beyond the common trigger elements. |
| How likely do you expect additional changes for this item in the future? | Low. |

### 3.2.13. `<scheduled-task:IdleTrigger>`

| Question | Answer |
|----|----|
| Type of item | New element (trigger). Mirrors Task Scheduler [idleTriggerType](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-idletriggertype-complextype). |
| Name of the item | `<scheduled-task:IdleTrigger>` |
| Parent element | `<scheduled-task:Triggers>` |
| Is it required or optional? | Optional. |
| Can it be specified multiple times? | Yes, within the 48-trigger limit of `<scheduled-task:Triggers>`. |
| Are there restrictions on its value? | Only the common trigger elements; there are no trigger-specific children. |
| Does this item require or exclude other parts of the manifest? | Idle detection is configured with `<scheduled-task:Settings>/<scheduled-task:IdleSettings>`. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | None. |
| How likely do you expect additional changes for this item in the future? | Low. |

### 3.2.14. `<scheduled-task:SessionStateChangeTrigger>`

| Question | Answer |
|----|----|
| Type of item | New element (trigger). Mirrors Task Scheduler [sessionStateChangeTriggerType](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-sessionstatechangetriggertype-complextype). |
| Name of the item | `<scheduled-task:SessionStateChangeTrigger>` |
| Parent element | `<scheduled-task:Triggers>` |
| Is it required or optional? | Optional. |
| Can it be specified multiple times? | Yes, within the 48-trigger limit of `<scheduled-task:Triggers>`. |
| Are there restrictions on its value? | <ul><li>The common trigger elements.</li><li>`<scheduled-task:Delay>` (optional): a [duration](#42-value-validation).</li><li>`<scheduled-task:StateChange>` (**required**): one of `ConsoleConnect`, `ConsoleDisconnect`, `RemoteConnect`, `RemoteDisconnect`, `SessionLock`, or `SessionUnlock`.</li></ul> Windows sets the trigger's `UserId` to the user for whom the package is registered; the manifest cannot specify it. |
| Does this item require or exclude other parts of the manifest? | No. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | Only session-state changes for the account for which the package is registered can fire this trigger. |
| How likely do you expect additional changes for this item in the future? | Low. |

### 3.2.15. `<scheduled-task:CalendarTrigger>`

| Question | Answer |
|----|----|
| Type of item | New element (trigger). Mirrors Task Scheduler [calendarTriggerType](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-calendartriggertype-complextype). |
| Name of the item | `<scheduled-task:CalendarTrigger>` |
| Parent element | `<scheduled-task:Triggers>` |
| Is it required or optional? | Optional. |
| Can it be specified multiple times? | Yes, within the 48-trigger limit of `<scheduled-task:Triggers>`. |
| Are there restrictions on its value? | <ul><li>The common trigger elements, plus an optional `<scheduled-task:RandomDelay>` (a [duration](#42-value-validation)).</li><li>**Exactly one** of `ScheduleByDay`, `ScheduleByWeek`, `ScheduleByMonth`, or `ScheduleByMonthDayOfWeek` (an `xs:choice`).</li><li>`DaysOfMonth` holds at most 32 `Day` elements; each is a day of the month (1 to 31) or `Last`.</li><li>`Weeks` holds at most 5 `Week` elements; each is `1` to `4` or `Last`.</li><li>See the reference table below.</li></ul> |
| Does this item require or exclude other parts of the manifest? | <ul><li>`ScheduleByMonthDayOfWeek` requires `DaysOfWeek`.</li><li>`StartBoundary` is required, because it supplies the start date and the time of day for calendar schedules.</li></ul> |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | Value formats and ranges are described in [Value Validation](#42-value-validation). See Examples 2 and 3. |
| How likely do you expect additional changes for this item in the future? | Low. |

`<scheduled-task:CalendarTrigger>` child elements:

| Element | Type / allowed values | Required? |
|----|----|----|
| Common trigger elements | See [Common trigger elements](#329-common-trigger-elements). | `StartBoundary` is **required**; the others are optional |
| `RandomDelay` | [Duration](#42-value-validation) | Optional |
| `ScheduleByDay` | Container: a daily schedule | Exactly one `ScheduleBy*` element is required |
| `ScheduleByDay/DaysInterval` | Integer from 1 to 365 | Optional |
| `ScheduleByWeek` | Container: a weekly schedule | Exactly one `ScheduleBy*` element is required |
| `ScheduleByWeek/WeeksInterval` | Integer from 1 to 52 | Optional |
| `ScheduleByWeek/DaysOfWeek` | Container of empty day elements: `Monday`, `Tuesday`, `Wednesday`, `Thursday`, `Friday`, `Saturday`, `Sunday` | Optional |
| `ScheduleByMonth` | Container: a monthly schedule by day of the month | Exactly one `ScheduleBy*` element is required |
| `ScheduleByMonth/DaysOfMonth` | Container of up to 32 `Day` elements; each is a day of the month (1 to 31) or `Last` | Optional |
| `ScheduleByMonth/Months` | Container of empty month elements: `January` through `December` | Optional |
| `ScheduleByMonthDayOfWeek` | Container: a monthly schedule by week and day of the week | Exactly one `ScheduleBy*` element is required |
| `ScheduleByMonthDayOfWeek/Weeks` | Container of up to 5 `Week` elements; each is `1`, `2`, `3`, `4`, or `Last` | Optional |
| `ScheduleByMonthDayOfWeek/DaysOfWeek` | Container of empty day elements, as for `ScheduleByWeek` | **Required** |
| `ScheduleByMonthDayOfWeek/Months` | Container of empty month elements, as for `ScheduleByMonth` | Optional |

### 3.2.16. `<scheduled-task:Settings>`

| Question | Answer |
|----|----|
| Type of item | New element (container) and its child elements. Mirrors Task Scheduler [settingsType](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-settingstype-complextype), plus [maintenance settings](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-maintenancesettings-maintenancesettingstype-element). |
| Name of the item | `<scheduled-task:Settings>` |
| Parent element | `<scheduled-task:ScheduledTask>` |
| Is it required or optional? | Optional. Task Scheduler's defaults apply to all omitted manifest settings. Windows deployment sets `Compatibility` to `TASK_COMPATIBILITY_V2_4` even when `<scheduled-task:Settings>` is absent. |
| Can it be specified multiple times? | No. At most once, and each child at most once. |
| Are there restrictions on its value? | <ul><li>`Priority` accepts integers from `2` (highest allowed) to `10` (lowest), or one of the [named priorities](#32161-priority-values).</li><li>`MultipleInstancesPolicy` is one of `Parallel`, `Queue`, `IgnoreNew`, or `StopExisting`.</li><li>Duration values and ranges are described in [Value Validation](#42-value-validation).</li><li>See the reference table below.</li></ul> |
| Does this item require or exclude other parts of the manifest? | <ul><li>`RestartOnFailure` requires both `Interval` and `Count`.</li><li>`MaintenanceSettings` requires `Period`. If `Deadline` is specified, the Packaging API checks that it is longer than `Period`.</li><li>`IdleSettings` applies to `IdleTrigger` and to `RunOnlyIfIdle`.</li></ul>See [Semantic Validation](#43-semantic-validation) for details of the Packaging API checks. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | <ul><li>`AllowHardTerminate` is always `true` and cannot be specified in the manifest. See [Scheduled Task Features Not Supported](#41-scheduled-task-features-not-supported).</li><li>Packaged apps can set `Hidden` to `true` without any additional capability or Microsoft Store policy requirement.</li><li>Whether and how `WakeToRun` is supported is still open (Open issue 1).</li></ul> |
| How likely do you expect additional changes for this item in the future? | Low. New settings could be added later. |

`<scheduled-task:Settings>` child elements. The default column shows the documented Task Scheduler default;
"—" means none is documented.

| Element | Type / allowed values | Required? | Task Scheduler default |
|----|----|----|----|
| `AllowStartOnDemand` | `xs:boolean` | Optional | `true` |
| `RestartOnFailure` | Container: `Interval` (a [duration](#42-value-validation) from `PT1M` to `P31D`) and `Count` (number of restart attempts, 1 to 65535), both required | Optional | No restart |
| `MultipleInstancesPolicy` | `Parallel`, `Queue`, `IgnoreNew`, or `StopExisting` | Optional | `IgnoreNew` |
| `DisallowStartIfOnBatteries` | `xs:boolean` | Optional | `true` |
| `StopIfGoingOnBatteries` | `xs:boolean` | Optional | `true` |
| `StartWhenAvailable` | `xs:boolean` | Optional | `false` |
| `RunOnlyIfNetworkAvailable` | `xs:boolean` | Optional | `false` |
| `WakeToRun` | `xs:boolean` | Optional | `false` |
| `Enabled` | `xs:boolean` | Optional | `true` |
| `Hidden` | `xs:boolean` | Optional | `false` |
| `IdleSettings` | Container: `StopOnIdleEnd` and `RestartOnIdle` (`xs:boolean`); both optional. Task Scheduler's deprecated `Duration` and `WaitTimeout` aren't supported. | Optional | `true`, `false` |
| `NetworkSettings` | Container: `Name` (string) and `Id` (GUID); both optional | Optional | — |
| `ExecutionTimeLimit` | [Duration](#42-value-validation); `PT0S` means no limit | Optional | `PT72H` |
| `Priority` | Integer `2` to `10` or a [named priority](#32161-priority-values) | Optional | `7` (`default` or `belowNormal`) |
| `RunOnlyIfIdle` | `xs:boolean` | Optional | `false` |
| `UseUnifiedSchedulingEngine` | `xs:boolean` | Optional | `false` |
| `DisallowStartOnRemoteAppSession` | `xs:boolean` | Optional | `false` |
| `MaintenanceSettings` | Container: `Period` (a [duration](#42-value-validation) of at least `P1D`, required); `Deadline` (optional duration of at least `P1D`, greater than `Period`); `Exclusive` (optional `xs:boolean`, default `false`) | Optional | Not a maintenance task |
| `Volatile` | `xs:boolean` | Optional | `false` |

For any `MaintenanceSettings`, `Period` is required. `Deadline` and `Exclusive` are optional.
When `Deadline` is present, the Packaging API rejects it unless it is longer than `Period`.

#### 3.2.16.1. Priority values

Windows deployment passes numeric `Priority` values from `2` through `10` unchanged to Task
Scheduler. It converts the following case-sensitive manifest names to their numeric equivalents:

| Manifest name | Task Scheduler priority |
|----|----|
| `aboveNormal` | `2` |
| `normal` | `5` |
| `belowNormal` | `7` |
| `default` | `7` |
| `lowest` | `9` |
| `idle` | `10` |

Omitting `Priority` has the same effect as specifying `default`, `belowNormal`, or `7`.
Use a number to specify `3`, `4`, `6`, or `8`.

<br>

# 4. General Commentary
`windows.scheduledTask` is a **package-scope** extension. It lives under
`<Package>/<Extensions>` in Main, Optional, and Framework packages. A package can declare
multiple tasks, and task names MUST be unique across the package. `Executable` and
`RuntimeBehavior` are required. `EntryPoint`, `StartPage`, and UWP apps (`windowsApp`) aren't
supported. See [Extension activation attributes](#325-extension-activation-attributes).

`<scheduled-task:ScheduledTask>` uses the Task Scheduler 2.0 element names for triggers, settings,
and supported registration information, as well as its `xs:duration` and `xs:dateTime` formats.

## 4.1. Scheduled Task Features Not Supported

The [Task Scheduler API](https://learn.microsoft.com/windows/win32/api/taskschd/nn-taskschd-itaskdefinition)
lets developers configure the following features that the manifest schema does not expose:

1. **Overriding `AllowHardTerminate`.** For tasks registered through the manifest,
   [`AllowHardTerminate`](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-allowhardterminate-settingstype-element)
   is always `true`, the Task Scheduler default. Developers cannot set or override it. Windows
   reserves the right to terminate the task to manage system resources and activity as needed.
2. **Custom actions and action sequences.** Each extension launches one packaged executable.
   The extension attributes take the place of `Actions/Exec`. Developers cannot supply an
   `Actions` collection, chain actions, or select a COM handler, email, or message action.
3. **Execution credentials and privileges.** The package registration determines the task's
   account. Declaring `BootTrigger` never switches the task to a service account. The manifest
   cannot supply `Principals`, select a different account, override the logon type or run level,
   or specify a trigger `UserId`.
4. **Task location and access control.** Windows chooses the Task Scheduler folder and manages
   permissions. Developers provide `scheduled-task:Name` for the task name, not an arbitrary path
   or a `RegistrationInfo/SecurityDescriptor`.
5. **System-managed registration metadata.** Task Scheduler sets `RegistrationInfo/URI` to the
   task path supplied by Windows deployment. Windows deployment sets
   [`Author`, `Date`, `Source`, and `Version`](#3271-system-managed-registration-metadata). The manifest
   accepts only `Description` and `Documentation` in `RegistrationInfo`.
6. **Overriding the task compatibility level.** Windows deployment registers every task with
   [`TASK_COMPATIBILITY_V2_4`](https://learn.microsoft.com/windows/win32/api/taskschd/ne-taskschd-task_compatibility).
   The manifest cannot specify `Compatibility`.
7. **Custom task data.** The manifest has no `Data` element for storing application-defined
   data in the task definition.
8. **Real-time and high priority.** The manifest rejects Task Scheduler
   [`Priority`](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-priority-settingstype-element)
   values `0` (real-time) and `1` (high) for all accounts.
9. **Deprecated Task Scheduler features.** The manifest doesn't accept elements or features that
   Task Scheduler documents as deprecated. For example, Task Scheduler documents
   [`IdleSettings/Duration` and `IdleSettings/WaitTimeout`](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-idlesettings-settingstype-element)
   as deprecated and no longer used, so `<scheduled-task:IdleSettings>` accepts only
   `StopOnIdleEnd` and `RestartOnIdle`. The deprecated email and message actions aren't available
   either (see item 2).
10. **`NetworkProfileName`.** Although the Task Scheduler XML schema documents this setting,
    task registration rejects it. Use `NetworkSettings/Name` or `NetworkSettings/Id` to specify a
    network profile instead.
11. **Event log triggers.** The manifest doesn't support Task Scheduler's
    [`EventTrigger`](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-eventtrigger-triggergroup-element),
    which starts a task when a matching entry is written to a Windows event log. A scheduled task
    can't be started by event log entries.
12. **Registration triggers.** The manifest doesn't support Task Scheduler's
    [`RegistrationTrigger`](https://learn.microsoft.com/windows/win32/taskschd/taskschedulerschema-registrationtrigger-triggergroup-element),
    which starts a task when the task is registered or updated. Registering or updating a package
    doesn't start its scheduled tasks.
13. **Trigger identifiers.** The manifest doesn't accept the optional Task Scheduler trigger `id`
    attribute. It does not affect scheduling, and Task Scheduler's trigger collection APIs identify
    triggers by their collection index.
14. **Automatic deletion of expired tasks.** The manifest doesn't accept
    [`Settings/DeleteExpiredTaskAfter`](https://learn.microsoft.com/windows/win32/api/taskschd/nf-taskschd-itasksettings-put_deleteexpiredtaskafter).
    Expiration stops scheduled starts but doesn't remove the task. Windows deployment deletes
    the task when a package update removes its declaration or the package is deregistered for
    the user.

## 4.2. Value Validation

The XSD restricts individual values to the formats and ranges Task Scheduler accepts. The Packaging
API enforces the remaining rules during [Semantic Validation](#43-semantic-validation).

**Durations.** Every duration element uses one simple type derived from `xs:duration`. Task
Scheduler rejects negative durations, year and month units, and fractional seconds, so the type
allows only days, hours, minutes, and whole seconds. Elements that have a range derive from it:

```xml
<xs:simpleType name="ST_Duration">
  <xs:restriction base="xs:duration">
    <xs:pattern value="P(\d+D)?(T(\d+H)?(\d+M)?(\d+S)?)?"/>
  </xs:restriction>
</xs:simpleType>

<xs:simpleType name="ST_Duration_1MinTo31Days">
  <xs:restriction base="ST_Duration">
    <xs:minInclusive value="PT1M"/>
    <xs:maxInclusive value="P31D"/>
  </xs:restriction>
</xs:simpleType>
```

Because these durations have no year or month part, any two of them can always be compared, so the
`minInclusive` and `maxInclusive` facets behave predictably.

| Item | XSD constraint |
|----|----|
| `scheduled-task:Name` | 1 to 64 characters (`xs:minLength` of `1` and `xs:maxLength` of `64`) |
| All durations | Days, hours, minutes, and whole seconds; not negative |
| `Repetition/Interval` and `RestartOnFailure/Interval` | `PT1M` to `P31D` |
| `Repetition/Duration` | At least `PT1M` |
| `MaintenanceSettings/Period` | At least `P1D` |
| `MaintenanceSettings/Deadline` | If present, at least `P1D` |
| `DaysInterval` | 1 to 365 |
| `WeeksInterval` | 1 to 52 |
| `DaysOfMonth/Day` | 1 to 31, or `Last` |
| `Weeks/Week` | 1 to 4, or `Last` |
| `RestartOnFailure/Count` | 1 to 65535 |
| `Priority` | `xs:union` of `xs:integer` restricted to `2` through `10` inclusive and `xs:string` restricted to the [priority names](#32161-priority-values) |
| `NetworkSettings/Id` | A GUID |
| `<scheduled-task:Triggers>` | At most 48 triggers |
| `StartBoundary` in `TimeTrigger` and `CalendarTrigger`; `StateChange` in `SessionStateChangeTrigger` | Required |

`StartBoundary` is required in only two trigger types, so the XSD doesn't inherit an optional
`StartBoundary` from a base type shared by every trigger. Each trigger type declares `StartBoundary`
itself, as required or optional.

## 4.3. Semantic Validation

During semantic validation of `AppxManifest.xml`, the Packaging API performs the following checks
because the extension's XSD can't express them:

1. **Extension scope.** Accept `<scheduled-task:Extension>` only under `<Package>/<Extensions>`.
   The shared extension substitution group also permits the element in application-scope extension
   containers at the XSD level. [Resource packages](https://learn.microsoft.com/uwp/schemas/appxpackage/uapmanifestschema/element-f-resourcepackage#remarks)
   can't declare `<Package>/<Extensions>` and therefore can't declare scheduled tasks.
2. **Runtime behavior and trust level.** Resolve each attribute independently:
   * Use `uap18:RuntimeBehavior` if present, otherwise `uap10:RuntimeBehavior`. Reject a missing
     runtime or any value other than `packagedClassicApp` or `win32App`.
   * Use `uap18:TrustLevel` if present, otherwise `uap10:TrustLevel`. If neither is present,
     use the default `TrustLevel` value (`appContainer`).

   For either runtime, `appContainer` doesn't require `runFullTrust` and `mediumIL` does.
   Existing capability rules apply without exception:
   * Main packages can declare `runFullTrust` in `<Capabilities>`. Framework packages use
     [`<uap15:Capabilities>`](https://learn.microsoft.com/uwp/schemas/appxpackage/uapmanifestschema/element-uap15-capabilities).
   * Optional and Resource packages can't declare capabilities in either form.
   * For a `mediumIL` task in an Optional package, Windows checks at deployment that the
     [Main package declares `runFullTrust`](https://learn.microsoft.com/windows/win32/appxpkg/troubleshooting#common-error-codes)
     and that the Optional package belongs to the Main package's
     [related set](https://learn.microsoft.com/windows/msix/package/optional-packages-with-executable-code).
3. **Task names.** Reject duplicate `scheduled-task:Name` values across all `<scheduled-task:Extension>`
   elements in the package, ignoring case. The package's tasks share the same Task Scheduler folder
   for a given user, so `Backup` and `backup` would name the same task.
4. **Trigger boundaries.** If a trigger specifies both `StartBoundary` and `EndBoundary`, compare
   their date and time values. Reject an end time that is earlier than or equal to the start time.
5. **Repetition duration.** If `Repetition/Duration` is present, compare it with `Interval` in the
   same `Repetition`. Reject a shorter duration. Equal durations are valid, even when expressed
   in different units (for example, `PT1H` and `PT60M`).
6. **Maintenance deadline.** For each `MaintenanceSettings` that specifies `Deadline`, compare it
   with `Period`. Reject a deadline that is shorter than or equal to the period.

## 4.4. Task Scheduler Reference

For the meaning of each trigger and setting, see the [Task Scheduler
documentation](https://learn.microsoft.com/windows/win32/taskschd/task-scheduler-start-page).

<br>

# 5. OPENISSUES
1. **`WakeToRun` setting**
    * **Question:** `WakeToRun` tells Task Scheduler to wake the computer when it's time to run the
      task, and to keep the computer awake until the task completes. This affects battery life and
      power use, and can wake a device the user expects to stay asleep. Should
      `WakeToRun` be:
      1. Not supported (rejected by schema validation, or always registered as `false`)?
      2. Supported, with no additional requirements?
      3. Supported, but only when the package is installed with administrator privileges?
      4. Supported, but only when the package declares a capability (an existing capability or a
         new one, and if so whether it's a restricted capability)?
    * **Current assumption:** Option 2. Supported with no additional requirements, mirroring the Task
      Scheduler schema.
    * **Decision needed:** Choose one of the options above. For option 3, define what "installed
      with administrator privileges" means (for example, provisioned for all users, or registered
      from an elevated process) and what happens when the requirement isn't met. For option 4,
      name the capability and define the validation behavior when it's missing.
    * **Recommendation:** Option 1. Don't support `WakeToRun`.
2. **Number of scheduled tasks per package**
    * **Question:** Should the manifest limit the number of scheduled tasks per package?
    * **Current assumption:** No task-specific limit is defined. The limit of 48 triggers applies
      to each task, not to the number of tasks.
    * **Decision needed:** Specify a package-level limit or confirm that none is needed.
    * **Recommendation:** Set a schema maximum of **100 scheduled tasks per package**. This follows
      the usual schema practice of choosing a finite limit well above expected use to prevent
      excessive resource consumption and reduce the risk of denial-of-service (DoS) attacks.
3. **`BootTrigger` support, registration account, and administrator privileges**
    * **Question:** Which registration model should apply when a task declares `BootTrigger`?
      1. **Not supported.** Don't support `BootTrigger`. The schema doesn't define it, and a
         manifest that declares it fails validation.
      2. **Existing `LocalSystem` registration.** Honor `BootTrigger` only when the package is
         registered for `LocalSystem`. Ignore the trigger for every other account.
      3. **Implicit `LocalSystem` registration.** Declaring `BootTrigger` implicitly registers the
         task for `LocalSystem`. Require administrator privileges to add or remove the package,
         as with packages that contain packaged services.
      4. **Explicit account.** Require `Principal/User` on the task and define the task for the
         specified account: `localSystem`, `localService`, or `networkService`. This mirrors how
         packaged services (`windows.service`) use the `StartAccount` attribute of
         [`<desktop6:Service>`](https://learn.microsoft.com/uwp/schemas/appxpackage/uapmanifestschema/element-desktop6-service)
         to specify the account the service runs under. When registering or deregistering the
         package, require administrator privileges if that account differs from the user for whom
         the package is being registered or deregistered.
    * **Current assumption:** Option 2. Declaring `BootTrigger` doesn't change the task's account.
    * **Decision needed:** Choose one of the four options.
    * **Recommendation:** Option 1. Don't support `BootTrigger`.
