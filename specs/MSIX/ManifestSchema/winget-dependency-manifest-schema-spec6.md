# 1. MSIX Manifest Specification

**Draft for private review. Not submitted or published.**

# 2. WinGet Dependency (`winget:Dependency`)

| Document | URL |
|---|---|
| GitHub Issue or Work Item | [62790277](https://task.ms/62790277) |
| Functional Specification | N/A |
| Design Specification | N/A |
| API Specification | N/A |

## 2.1. Overview

MSIX packages can require unpackaged software components, such as .NET Desktop Runtime or WebView2 Runtime. This proposal adds a declarative `winget:Dependency` element to the MSIX package manifest so a package can identify a dependency using [Windows Package Manager (WinGet)](https://learn.microsoft.com/en-us/windows/package-manager/) terminology.

The element identifies a WinGet package by its exact `PackageIdentifier`, optionally specifies a minimum acceptable WinGet package version, and indicates whether the dependency is optional.

MSIX Deployment defers WinGet package management to WinGet. Policy, administration, restrictions and other behavior regarding WinGet packages is delegated to WinGet to manage.

| Question | Answer |
|---|---|
| Which components will use the proposed manifest information? | MSIX manifest producers, validators, readers, and deployment components that need to recognize WinGet dependency declarations. |
| On which platform(s) will this feature be supported? | Desktop, Server - version >= 10.0.26100.0 (Ge). |
| Is this feature associated with a new API? | No |

# 3. Schema

Introduce a new `winget:Dependency` element under the package-level `<Dependencies>` element, with namespace and alias `xmlns:winget="http://schemas.microsoft.com/appx/manifest/winget"`.

| Attribute | Type | Required | Default | Description |
|---|---|---|---|---|
| `PackageIdentifier` | WinGet package identifier string | Yes | None | Exact WinGet package identifier. |
| `MinVersion` | WinGet package version string | No | None | Minimum acceptable package version. Omission means no minimum-version constraint. |
| `Optional` | Boolean | No | `false` | Declares whether the dependency is optional. |

`PackageIdentifier` and `MinVersion` follow the corresponding WinGet manifest schema constraints. `MinVersion` is not restricted to MSIX's four-component numeric version representation.

## 3.1. Examples

### 3.1.1. Example 1

An MSIX package declares a required .NET Desktop Runtime dependency with a minimum version, and an optional WebView2 Runtime dependency without a minimum version.

```xml
<Package
    xmlns="http://schemas.microsoft.com/appx/manifest/foundation/windows10"
    xmlns:winget="http://schemas.microsoft.com/appx/manifest/winget"
    IgnorableNamespaces="winget">
  <!-- Other required manifest elements omitted. -->
  <Dependencies>
    <TargetDeviceFamily Name="Windows.Desktop"
                        MinVersion="10.0.26100.0"
                        MaxVersionTested="10.0.26100.0" />
    <winget:Dependency PackageIdentifier="Microsoft.DotNet.DesktopRuntime.8"
                       MinVersion="8.0.10"
                       Optional="false" />
    <winget:Dependency PackageIdentifier="Microsoft.EdgeWebView2Runtime"
                       Optional="true" />
  </Dependencies>
</Package>
```

## 3.2. Details

### 3.2.1. `winget:Dependency` element

| Question | Answer |
|---|---|
| Type of item | New element. |
| Name of the item | `<winget:Dependency>` |
| Parent element | Package-level `<Dependencies>`. |
| Is it required or optional? | Optional. If absent, no WinGet dependencies are declared. |
| Can it be specified multiple times? | Yes, up to **128** occurrences. Duplicate `PackageIdentifier` declarations are not allowed. |
| Are there restrictions on its value? | Empty element with the attributes described below; no child elements or text content. |
| Does this item require or exclude other parts of the manifest? | Requires the containing `<Dependencies>` element and the `winget` namespace declaration. Does not replace or exclude existing dependency elements. No new capability proposed. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable; no payload path. |
| Any other validations or restrictions? | Element placement, occurrence limit, and uniqueness rules must be incorporated into the MSIX manifest schemas. |
| How likely do you expect additional changes for this item in the future? | Possible extensions, but v1 intentionally has only three attributes. |

### 3.2.2. `PackageIdentifier` attribute

| Question | Answer |
|---|---|
| Type of item | New attribute. |
| Name of the item | `PackageIdentifier` |
| Parent element | `<winget:Dependency>`. |
| Is it required or optional? | Required; no default. |
| Can it be specified multiple times? | No, once per element. |
| Are there restrictions on its value? | Follow [WinGet's `PackageIdentifier` schema](https://github.com/microsoft/winget-cli/blob/master/schemas/JSON/manifests/latest/manifest.installer.latest.json): dot-separated identifier with 2–8 nonempty segments, each at most 32 characters, total length at most 128; excludes whitespace and prohibited filename/control characters. This complies with WinGet schema version **1.31.0**. |
| Does this item require or exclude other parts of the manifest? | No additional requirements. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | Exact WinGet package identifier, not a display name or publisher distinguished name. |
| How likely do you expect additional changes for this item in the future? | Low; intended to remain aligned with WinGet package identity. |

### 3.2.3. `MinVersion` attribute

| Question | Answer |
|---|---|
| Type of item | New attribute. |
| Name of the item | `MinVersion` |
| Parent element | `<winget:Dependency>`. |
| Is it required or optional? | Optional; omission imposes no minimum-version constraint. |
| Can it be specified multiple times? | No, once per element. |
| Are there restrictions on its value? | Follow WinGet schema v1.31.0 `PackageVersion`: nonempty string, maximum 128 characters; disallows `\ / : * ? " < > |` and U+0001–U+001F in its JSON schema. Not restricted to SemVer, numeric-only, or four-component versions. |
| Does this item require or exclude other parts of the manifest? | No additional requirements. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | Version meaning and ordering follow WinGet; MSIX schema validates syntax rather than version ordering. |
| How likely do you expect additional changes for this item in the future? | Low; intended to follow WinGet version representation. |

### 3.2.4. `Optional` attribute

| Question | Answer |
|---|---|
| Type of item | New attribute. |
| Name of the item | `Optional` |
| Parent element | `<winget:Dependency>`. |
| Is it required or optional? | Optional; default `false`. |
| Can it be specified multiple times? | No, once per element. |
| Are there restrictions on its value? | XML Schema boolean. |
| Does this item require or exclude other parts of the manifest? | No additional requirements. |
| If this item specifies the path to a payload file in the package, does the file need to remain unencrypted even if the package is encrypted? | Not applicable. |
| Any other validations or restrictions? | No |
| How likely do you expect additional changes for this item in the future? | Low. |

## 3.3. Proposed XML Schema types

The following **XML Schema 1.0-compatible** definitions provide concrete types for `PackageIdentifier`, `MinVersion`, and `Optional`. The containing `<Dependencies>` content model permits up to 128 occurrences (`maxOccurs="128"`).

```xml
<xs:schema xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:w="http://schemas.microsoft.com/appx/manifest/winget" targetNamespace="http://schemas.microsoft.com/appx/manifest/winget" elementFormDefault="qualified">
<xs:simpleType name="WinGetPackageIdentifierType"><xs:restriction base="xs:string"><xs:maxLength value="128"/><xs:pattern value='[^.\s\\/:*?&quot;&lt;&gt;|\p{Cc}]{1,32}(\.[^.\s\\/:*?&quot;&lt;&gt;|\p{Cc}]{1,32}){1,7}'/></xs:restriction></xs:simpleType>
<xs:simpleType name="WinGetPackageVersionType"><xs:restriction base="xs:string"><xs:minLength value="1"/><xs:maxLength value="128"/><xs:pattern value='[^\\/:*?&quot;&lt;&gt;|\p{Cc}]+'/></xs:restriction></xs:simpleType>
<xs:complexType name="DependencyType"><xs:attribute name="PackageIdentifier" type="w:WinGetPackageIdentifierType" use="required"/><xs:attribute name="MinVersion" type="w:WinGetPackageVersionType" use="optional"/><xs:attribute name="Optional" type="xs:boolean" use="optional" default="false"/></xs:complexType>
<xs:element name="Dependency" type="w:DependencyType"/></xs:schema>
```

The `WinGetPackageIdentifierType` pattern enforces 2–8 dot-separated segments (1–32 characters each) and a total maximum of 128 characters. `WinGetPackageVersionType` enforces 1–128 characters and excludes the prohibited punctuation. The `\p{Cc}` category additionally excludes Unicode C0/C1 control characters; this is slightly stricter than WinGet's JSON pattern, which explicitly excludes U+0001–U+001F. XML 1.0 itself disallows most C0 controls. This stricter rule is intentional for a well-formed manifest attribute.

XML Schema patterns match the entire attribute value and do not use JSON Schema's `^`/`$` anchors. The patterns above were compiled and exercised with an XML Schema 1.0 validator against valid and invalid identifiers, versions, punctuation, whitespace, and control-character cases.

# 4. General Commentary

The existing `win32dependencies:ExternalDependency` element uses `Name` and `Publisher` identity fields and is subject to App Installer-specific handling and an allowlist. The proposed `winget:Dependency` instead uses an exact WinGet `PackageIdentifier` without a separate `Publisher` distinguished name, so it does not inherit those constraints. A `Source` attribute is not included in v1; whether source disambiguation is needed remains an open schema-design question.

The WinGet manifest JSON schemas define the intended syntactic constraints for `PackageIdentifier` and `PackageVersion`. XML Schema has a different regular-expression dialect, so those constraints are transcribed and tested rather than copied verbatim.

**References**

- [WinGet manifest schema v1.31.0](https://github.com/microsoft/winget-cli/blob/master/schemas/JSON/manifests/latest/manifest.installer.latest.json)
- [WinGet version manifest documentation](https://github.com/microsoft/winget-pkgs/blob/master/doc/manifest/schema/1.6.0/version.md)
- [Existing `win32dependencies:ExternalDependency` element](https://learn.microsoft.com/en-us/uwp/schemas/appxpackage/uapmanifestschema/element-win32dependencies-externaldependency)

# 5. OPENISSUES

1. CONSIDER adding an optional `Source` attribute to disambiguate identical identifiers from different configured WinGet sources. **RECOMMEND: Not included in v1.**
