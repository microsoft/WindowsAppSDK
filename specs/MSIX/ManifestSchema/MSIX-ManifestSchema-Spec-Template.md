- [1. MSIX Manifest Specification](#1-msix-manifest-specification)
- [2. ***\*\*\*TODO\*\*\*: Name of your feature (e.g. UninstallTask)***](#2-todo-name-of-your-feature-eg-uninstalltask)
  - [2.1. Overview](#21-overview)
- [3. Schema](#3-schema)
  - [3.1. Examples](#31-examples)
    - [3.1.1. Example 1](#311-example-1)
  - [3.2. Details](#32-details)
- [4. General Commentary](#4-general-commentary)
- [5. OPENISSUES](#5-openissues)

# 1. MSIX Manifest Specification

***DIRECTIONS:***
1. Copy this template to a new file and rename for your request
1. Edit/Replace all \*\*\*TODO\*\*\*
1. Delete these DIRECTIONS :-)
1. Save the new file to `specs/MSIX/ManifestSchema/<name>-spec.md` in the [WindowsAppSDK GitHub repository](https://github.com/Microsoft/WindowsAppSDK)
1. Create a pull request with your completed spec for review

<br>

# 2. ***\*\*\*TODO\*\*\*: Name of your feature (e.g. UninstallTask)***
| Document                  | URL                                     |
|---------------------------|-----------------------------------------|
| GitHub Issue or Work Item | ***\*\*\*TODO\*\*\**** *e.g. https://task/ms/123456]* or *[#12345](https://github.com/microsoft/WindowsAppSDK/issues/12345)* |
| Functional Specification  | ***\*\*\*TODO\*\*\**** *Link to associated functional spec*           |
| Design Specification      | ***\*\*\*TODO\*\*\**** *Link to associated dev design spec*           |
| API Specification         | ***\*\*\*TODO\*\*\**** *Link to associated API spec*                  |

## 2.1. Overview
***\*\*\*TODO\*\*\**** Describe the end-to-end scenarios that are enabled by this feature, and their business justification.

| Question | Answer |
|----|----|
| Which components will use the proposed manifest information? | ***\*\*\*TODO\*\*\**** *\[List components and describe how they will use the information.\]* |
| On which platform(s) will this feature be supported? | ***\*\*\*TODO\*\*\**** *\[e.g. onecore/desktop/server/xbox/.... Describe why.\]* |
| Is this feature associated with a new API? | ***\*\*\*TODO\*\*\**** *\[If yes, provide link to API spec\]* |

<br>

# 3. Schema
***\*\*\*TODO\*\*\**** Describe in prose what information will be added to the manifest, and the purpose of each piece of information.

## 3.1. Examples
***\*\*\*TODO\*\*\**** Add at least one example of how the information will be declared in the manifest, in XML form.
Copy the template for additional examples if needed.

### 3.1.1. Example 1
***\*\*\*TODO\*\*\**** Describe the scenario covered by this example.

```xml
<!-- ***TODO*** Example AppxManifest.xml snippet BEGIN -->
<Package>
  <Applications>
    <Application Id="abc" ...>
      <dsm:Extension Category="windows.diagnosticServiceModule">
        <dsm:DiagnosticServiceModules>
          <dsm:DiagnosticServiceModule File="mscordaccore.dll"/>
        </dsm:DiagnosticServiceModules>
      </dsm:Extension>
...
<!-- ***TODO*** Example AppxManifest.xml snippet END -->
```

## 3.2. Details
***\*\*\*TODO\*\*\**** For each item (element, attribute, enumeration, etc.) being added to the manifest, make a copy of the table below and fill out its details.

| Question | Answer |
|----|----|
| Type of item | ***\*\*\*TODO\*\*\**** *\[e.g. New element, new attribute, modification of existing element, etc.\]* |
| Name of the item | ***\*\*\*TODO\*\*\**** *\[e.g. \<DiagnosticServiceModule\>\]* |
| Parent element | ***\*\*\*TODO\*\*\**** *\[e.g. \<Package>\\\<Extension\>. For new extension categories, specify if this is an application-level extension or a package-level extension.\]* |
| Is it required or optional? | ***\*\*\*TODO\*\*\**** *\[If optional, what is the default behavior if not specified?\]* |
| Can it be specified multiple times? | ***\*\*\*TODO\*\*\**** *\[If multiple, is there a max limit?  Does it need to have a unique value each time?\]* |
| Are there restrictions on its value? | ***\*\*\*TODO\*\*\**** *\[e.g. only numbers between 0-255, only "light" or "dark", only paths to payload files which exist in the package, etc.\]* |
| Does this item require or exclude other parts of the manifest? | ***\*\*\*TODO\*\*\**** *\[e.g. this can only be specified if manifest declares "fullTrust" capability, manifest cannot also declare \<Widgets\> if this is specified, etc.\]* |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | ***\*\*\*TODO\*\*\**** *\[e.g. yes, this is a logo image that must be visible to the user before they download and decrypt the full package.\]* |
| Any other validations or restrictions? | ***\*\*\*TODO\*\*\**** *\[List any other applicable validations or restrictions.\]* |
| How likely do you expect additional changes for this item in the future? | ***\*\*\*TODO\*\*\**** *\[Explain.\]* |

<br>

# 4. General Commentary
***\*\*\*TODO\*\*\**** Describe any other relevant or contextual information not covered above.

# 5. OPENISSUES
***\*\*\*TODO\*\*\**** Numbered list of open issues (if any). If none then replace this with "N/A"
