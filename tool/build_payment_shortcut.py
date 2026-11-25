#!/usr/bin/env python3
"""Build the installable action chain; notification-app selection is user-owned.

The plist is a source artifact, not a signed distribution file. Run Apple's
`shortcuts sign --mode anyone` to make the .shortcut distributable.
"""
import argparse
import plistlib
import uuid
import subprocess
from pathlib import Path

parser = argparse.ArgumentParser()
parser.add_argument('--bundle-id', default='com.example.todaySchedule')
parser.add_argument('--team-id')
parser.add_argument('--output', default='shortcuts/AIOS-Payment-Auto.unsigned.plist')
parser.add_argument('--sign', action='store_true')
args = parser.parse_args()

def uid():
    return str(uuid.uuid4()).upper()

# This is the incoming notification text, never clipboard or Ask for Input.
shortcut_input = {'Value': {'Type': 'ExtensionInput'}, 'WFSerializationType': 'WFTextTokenAttachment'}
descriptor = {'BundleIdentifier': args.bundle_id, 'AppIntentIdentifier': 'ImportPaymentNotificationIntent', 'Name': 'AIOS'}
if args.team_id:
    descriptor['TeamIdentifier'] = args.team_id
workflow = {
    'WFWorkflowName': 'AIOS 결제 자동 기록',
    'WFWorkflowClientVersion': '3661.0.4',
    'WFWorkflowClientRelease': '26.0',
    'WFWorkflowHasOutputFallback': False,
    'WFQuickActionSurfaces': [],
    'WFWorkflowOutputContentItemClasses': [],
    'WFWorkflowMinimumClientVersion': 900,
    'WFWorkflowMinimumClientVersionString': '900',
    'WFWorkflowHasShortcutInputVariables': True,
    'WFWorkflowInputContentItemClasses': ['WFStringContentItem', 'WFRichTextContentItem'],
    'WFWorkflowTypes': [],
    'WFWorkflowIcon': {'WFWorkflowIconStartColor': 4282601983, 'WFWorkflowIconGlyphNumber': 61440},
    'WFWorkflowImportQuestions': [],
    'WFWorkflowActions': [{
        'WFWorkflowActionIdentifier': f'{args.bundle_id}.ImportPaymentNotificationIntent',
        'WFWorkflowActionParameters': {
            'AppIntentDescriptor': descriptor,
            'UUID': uid(), 'OpenWhenRun': False,
            'notificationText': shortcut_input, 'sourceApp': '금융 앱 알림', 'notificationIdentifier': '',
        },
    }],
}
path = Path(args.output)
path.parent.mkdir(parents=True, exist_ok=True)
path.write_bytes(plistlib.dumps(workflow, fmt=plistlib.FMT_XML, sort_keys=False))
binary = path.with_name('AIOS-Payment-Auto.unsigned.shortcut')
binary.write_bytes(plistlib.dumps(workflow, fmt=plistlib.FMT_BINARY, sort_keys=False))
print(path)
print(binary)
if args.sign:
    subprocess.run(['shortcuts', 'sign', '--mode', 'anyone', '--input', str(binary),
        '--output', str(path.with_name('AIOS-Payment-Auto.shortcut'))], check=True)
