#!/usr/bin/env python3
"""Patch SwiftPM dependency checkouts so they build with xtool on Linux.

Run by scripts/xtool-dev.sh inside the Linux mirror after `swift package resolve`.
Only touches .build/checkouts in that mirror; the repo and Xcode builds are unaffected.

xtool's Darwin SDK has no momc (Core Data model compiler) or actool (asset
catalog compiler) on Linux, so for SuperwallKit we:
  1. replace the .xcdatamodeld with an equivalent NSManagedObjectModel built in code
  2. replace the .xcassets (vector PDFs) with loose @2x/@3x PNGs, which
     UIImage(named:in:compatibleWith:) loads from Bundle.module the same way
"""
import json
import re
import shutil
import subprocess
import sys
from pathlib import Path

MARKER = ".xtool-patched-v1"


def patch_superwall(root: Path) -> None:
    if (root / MARKER).exists():
        print(f"    {root.name}: already patched")
        return
    # SwiftPM leaves dependency checkouts read-only.
    subprocess.run(["chmod", "-R", "u+w", str(root)], check=True)
    kit = root / "Sources" / "SuperwallKit"

    # --- 1. Core Data model in code ---------------------------------------
    stack = kit / "Storage" / "Core Data" / "CoreDataStack.swift"
    src = stack.read_text()
    model_xml = (kit / "Storage" / "Core Data" / "SuperwallKit_Model.xcdatamodeld"
                 / "Model.xcdatamodel" / "contents").read_text()
    # Fail loudly if Superwall changes its schema, rather than silently diverging.
    expected_entities = {"EventData", "TriggerRuleOccurrence"}
    found = set(re.findall(r'<entity name="([^"]+)"', model_xml))
    if found != expected_entities:
        sys.exit(f"SuperwallKit Core Data entities changed: {sorted(found)}; update {__file__}")
    expected_attrs = ['name="createdAt"', 'name="id"', 'name="name"', 'name="parameters"',
                      'name="occurrenceKey"']
    if model_xml.count("<attribute ") != 6 or not all(a in model_xml for a in expected_attrs):
        sys.exit(f"SuperwallKit Core Data attributes changed; update {__file__}")

    start = src.index("  static let managedObject: NSManagedObjectModel = {")
    end = src.index("\n  }()\n", start) + len("\n  }()\n")
    src = src[:start] + '''  // xtool/Linux build: momc is unavailable, so SuperwallKit_Model.xcdatamodeld
  // is reproduced in code (patched by scripts/xtool_patch_deps.py).
  static let managedObject: NSManagedObjectModel = {
    func attribute(_ name: String, _ type: NSAttributeType) -> NSAttributeDescription {
      let attribute = NSAttributeDescription()
      attribute.name = name
      attribute.attributeType = type
      attribute.isOptional = false
      return attribute
    }
    func index(
      _ name: String,
      _ elements: [(NSPropertyDescription, Bool)]
    ) -> NSFetchIndexDescription {
      NSFetchIndexDescription(name: name, elements: elements.map { property, ascending in
        let element = NSFetchIndexElementDescription(property: property, collationType: .binary)
        element.isAscending = ascending
        return element
      })
    }

    let eventData = NSEntityDescription()
    eventData.name = "EventData"
    eventData.managedObjectClassName = NSStringFromClass(ManagedEventData.self)
    let eventCreatedAt = attribute("createdAt", .dateAttributeType)
    let eventId = attribute("id", .stringAttributeType)
    let eventName = attribute("name", .stringAttributeType)
    let eventParameters = attribute("parameters", .binaryDataAttributeType)
    eventData.properties = [eventCreatedAt, eventId, eventName, eventParameters]
    eventData.indexes = [
      index("byNameAndCreatedAtIndex", [(eventName, true), (eventCreatedAt, false)]),
      index("byNameIndex", [(eventName, true)])
    ]

    let occurrence = NSEntityDescription()
    occurrence.name = "TriggerRuleOccurrence"
    occurrence.managedObjectClassName = NSStringFromClass(ManagedTriggerRuleOccurrence.self)
    let occurrenceCreatedAt = attribute("createdAt", .dateAttributeType)
    let occurrenceKey = attribute("occurrenceKey", .stringAttributeType)
    occurrence.properties = [occurrenceCreatedAt, occurrenceKey]
    occurrence.indexes = [
      index("byCreatedAtAndOccuranceKey", [(occurrenceCreatedAt, false), (occurrenceKey, true)]),
      index("byOccurrenceKey", [(occurrenceKey, true)])
    ]

    let model = NSManagedObjectModel()
    model.entities = [eventData, occurrence]
    return model
  }()
''' + src[end:]
    stack.write_text(src)
    shutil.rmtree(kit / "Storage" / "Core Data" / "SuperwallKit_Model.xcdatamodeld")

    # --- 2. Asset catalog -> loose PNGs ------------------------------------
    catalog = kit / "Resources" / "Superwall_Assets.xcassets"
    out = kit / "Resources" / "SuperwallImages"
    out.mkdir(exist_ok=True)
    for imageset in sorted(catalog.glob("*.imageset")):
        name = imageset.stem
        contents = json.loads((imageset / "Contents.json").read_text())
        files = [i["filename"] for i in contents["images"] if i.get("filename")]
        if len(files) != 1 or not files[0].endswith(".pdf"):
            sys.exit(f"Unexpected imageset layout in {imageset}: {files}")
        pdf = imageset / files[0]
        for scale in (2, 3):
            # PDF points == UIKit points, so 72 dpi * scale gives @Nx pixels.
            subprocess.run(
                ["pdftoppm", "-png", "-singlefile", "-r", str(72 * scale),
                 str(pdf), str(out / f"{name}@{scale}x")],
                check=True,
            )
    shutil.rmtree(catalog)

    manifest = root / "Package.swift"
    text = manifest.read_text()
    old = '.process("Resources/Superwall_Assets.xcassets")'
    if old not in text:
        sys.exit(f"{manifest}: expected {old}; update {__file__}")
    manifest.write_text(text.replace(old, '.process("Resources/SuperwallImages")'))

    (root / MARKER).write_text("patched by scripts/xtool_patch_deps.py\n")
    print(f"    {root.name}: patched (Core Data model in code, {len(list(out.iterdir()))} PNGs)")


def main() -> None:
    checkouts = Path(sys.argv[1] if len(sys.argv) > 1 else ".build/checkouts")
    superwall = checkouts / "Superwall-iOS"
    if superwall.exists():
        patch_superwall(superwall)


if __name__ == "__main__":
    main()
