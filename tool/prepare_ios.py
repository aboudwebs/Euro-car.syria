#!/usr/bin/env python3
"""Raise generated iOS app and CocoaPods targets to the ML Kit minimum iOS version."""
from pathlib import Path
import re
import sys

root = Path(__file__).resolve().parents[1]
podfile = root / "ios" / "Podfile"
project = root / "ios" / "Runner.xcodeproj" / "project.pbxproj"

if not podfile.is_file() or not project.is_file():
    sys.exit("Generated iOS host project is missing; run flutter create --platforms=ios first.")

pod_text = podfile.read_text()
platform_line = "platform :ios, '15.5'"
if re.search(r"^\s*platform\s+:ios,", pod_text, flags=re.MULTILINE):
    pod_text = re.sub(r"^\s*platform\s+:ios,.*$", platform_line, pod_text, count=1, flags=re.MULTILINE)
else:
    pod_text = platform_line + "\n" + pod_text

# CocoaPods applies this to every plugin target, including google_mlkit_commons.
# Add the target override immediately before the final end of post_install.
# Flutter's generated Podfile may contain nested blocks; matching the first "end"
# would insert into the wrong scope and can corrupt the generated Podfile.
post_install_start = re.search(r"^post_install\\s+do\\s+\\|installer\\|\\s*$", pod_text, flags=re.MULTILINE)
if not post_install_start:
    sys.exit("Could not locate Flutter's post_install block in generated Podfile.")
lines = pod_text.splitlines(keepends=True)
start_line = next(i for i, line in enumerate(lines) if re.match(r"^post_install\\s+do\\s+\\|installer\\|\\s*$", line.rstrip("\\n")))
end_line = len(lines) - 1
while end_line > start_line and not re.match(r"^end\\s*$", lines[end_line].strip()):
    end_line -= 1
if end_line <= start_line:
    sys.exit("Could not locate the end of Flutter's post_install block.")
body = "".join(lines[start_line:end_line])
if "IPHONEOS_DEPLOYMENT_TARGET" not in body:
    lines.insert(end_line, """
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.5'
    end
  end
""")
    pod_text = "".join(lines)
podfile.write_text(pod_text)

project_text = project.read_text()
project_text, replacements = re.subn(
    r"IPHONEOS_DEPLOYMENT_TARGET\s*=\s*[^;]+;",
    "IPHONEOS_DEPLOYMENT_TARGET = 15.5;",
    project_text,
)
if replacements == 0:
    sys.exit("No iOS deployment target found in Runner.xcodeproj/project.pbxproj.")
project.write_text(project_text)
print(f"Configured iOS deployment target 15.5 (updated {replacements} Xcode settings).")
