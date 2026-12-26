#!/usr/bin/env python3
"""Check copy constraints and explicitly report external submission blockers."""
import json, plistlib, re, sys
from pathlib import Path
root=Path(__file__).resolve().parents[1]
data=json.loads((root/'AppStore/metadata.json').read_text())
for locale,copy in data['localizations'].items():
 for key,limit in [('name',30),('subtitle',30),('promotionalText',170),('keywords',100),('description',4000)]:
  assert len(copy[key])<=limit, f'{locale}.{key}: {len(copy[key])}/{limit}'
for locale in ['ja','en-US']:
 assert len(data['product'][locale]['name'])<=30
 assert len(data['product'][locale]['description'])<=55, f'{locale} IAP description exceeds 55 characters'
config=json.loads((root/'Configuration/Izzy.storekit').read_text())
assert config['products'][0]['productID']==data['product']['id']
# The local StoreKit product shows what a customer pays today: the launch price while the
# early-release discount runs, the standard price once it is changed back.
assert config['products'][0]['displayPrice']==str(data['product'].get('launchPriceJPY') or data['product']['standardPriceJPY'])
assert data['product']['launchPriceJPY'] is None or data['product']['launchPriceJPY']<data['product']['standardPriceJPY']
assert config['products'][0]['type']=='NonConsumable'
assert not config['subscriptionGroups']

# Validate the source that will be submitted, not only listing copy lengths.
project=(root/'project.yml').read_text()
assert re.search(r'CURRENT_PROJECT_VERSION:\s*[\'\"]?'+re.escape(data['build'])+r'[\'\"]?\s*$',project,re.M)
assert re.search(r'MARKETING_VERSION:\s*[\'\"]?'+re.escape(data['version'])+r'[\'\"]?\s*$',project,re.M)
support=(root/'Izzy/Services/AppSupport.swift').read_text()
for key in ['supportURL','privacyPolicyURL']:
 assert 'URL(string: "'+data['requiredBeforeSubmission'][key]+'")' in support, f'{key} differs between app and listing'
assert data['requiredBeforeSubmission']['supportEmail'] in support
privacy=plistlib.loads((root/'Izzy/PrivacyInfo.xcprivacy').read_bytes())
assert privacy['NSPrivacyTracking'] is False
assert privacy['NSPrivacyTrackingDomains']==[]
# Izzy's own analytics: product interaction, for analytics, not linked to a person and not
# tracking. Anything beyond this one entry is a change the store listing has to describe too.
assert privacy['NSPrivacyCollectedDataTypes']==[{
 'NSPrivacyCollectedDataType': 'NSPrivacyCollectedDataTypeProductInteraction',
 'NSPrivacyCollectedDataTypeLinked': False,
 'NSPrivacyCollectedDataTypePurposes': ['NSPrivacyCollectedDataTypePurposeAnalytics'],
 'NSPrivacyCollectedDataTypeTracking': False,
}], 'Re-answer App Privacy in App Store Connect before changing what the app collects.'
# The one required-reason API in the app: its own defaults (Analytics, ReferralCenter, @AppStorage). App Store
# Connect does not accept an app that uses one without declaring it, so a search of the source backs this up.
assert privacy['NSPrivacyAccessedAPITypes']==[{
 'NSPrivacyAccessedAPIType': 'NSPrivacyAccessedAPICategoryUserDefaults',
 'NSPrivacyAccessedAPITypeReasons': ['CA92.1'],
}], 'Re-audit required-reason API use before changing the manifest.'
source='\n'.join(p.read_text() for d in ['Izzy','IzzyWidget'] for p in sorted((root/d).rglob('*.swift')))
undeclared=re.findall(r'systemUptime|mach_absolute_time|attributesOfItem|(?:creation|modification)Date\b|contentModificationDateKey|volumeAvailableCapacity\w*|systemFreeSize|activeInputModes|UserDefaults\(suiteName|\b(?:f|l)?stat\(|getattrlist',source)
assert not undeclared, f'Required-reason API not declared in PrivacyInfo.xcprivacy: {sorted(set(undeclared))}'
# The widget ships without a manifest of its own, so nothing it compiles, Core and the tokens included, may use defaults.
widget=[*(root/'IzzyWidget').rglob('*.swift'),*(root/'Izzy/Core').rglob('*.swift'),root/'Izzy/Views/DesignTokens.swift']
undeclared=[p.name for p in widget if re.search(r'\bUserDefaults\b|@AppStorage',p.read_text())]
assert not undeclared, f'The widget would use UserDefaults without declaring it: {undeclared}'
# A symbol newer than the deployment target compiles and then draws nothing on the oldest supported iOS. macOS
# keeps the list of when each one arrived.
symbols=Path('/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist')
if symbols.exists():
 listed=plistlib.loads(symbols.read_bytes())
 oldest=tuple(int(n) for n in re.search(r'iOS:\s*[\'"]?([\d.]+)',project).group(1).split('.'))
 late=[]
 for name in sorted(set(re.findall(r'\b(?:systemName|systemImage|symbol):[^\n]*',source))):
  for symbol in re.findall(r'"([a-z0-9.]+)"',name):
   arrived=listed['year_to_release'].get(str(listed['symbols'].get(symbol)),{}).get('iOS')
   if arrived and tuple(int(n) for n in arrived.split('.'))>oldest: late.append(f'{symbol} (iOS {arrived})')
 assert not late, f'SF Symbols missing on the oldest supported iOS: {sorted(set(late))}'
# Recording and the microphone permission were removed in build 21 (05d1d21); validate_archive.py
# asserts the purpose string never ships, so nothing here may require one.
purpose=json.loads((root/'Izzy/Resources/InfoPlist.xcstrings').read_text())
assert 'NSMicrophoneUsageDescription' not in purpose['strings'], 'Microphone purpose string must not return.'
catalog=json.loads((root/'Izzy/Resources/Localizable.xcstrings').read_text())
for key in ['Settings','Restore purchases','Contact support','Privacy policy','Read privacy policy online','Terms of use']:
 assert catalog['strings'][key]['localizations']['ja']['stringUnit']['value'].strip(), f'Missing Japanese review-facing copy: {key}'
# App Review Notes: the text between the two rules is what gets pasted, and App Store
# Connect caps the field at 4,000 characters.
notes=(root/'AppStore/REVIEW-NOTES.md').read_text().split('\n---\n')
assert len(notes)>=3, 'REVIEW-NOTES.md must hold the pasted text between two --- rules'
assert len(notes[1].strip())<=4000, f'App Review notes are {len(notes[1].strip())}/4000 characters'
missing=[k for k,v in data['requiredBeforeSubmission'].items() if not v]
# Apple's price point identifier is opaque and not worth transcribing; what matters is that the
# price was set and read back in App Store Connect.
if not data['product'].get('priceConfirmedAt'): missing.append('priceConfirmedAt')
print('Local metadata limits and product consistency: PASS')
print('Version, support links, privacy manifest and review-facing localization: PASS')
print('Remaining external inputs: '+', '.join(missing))
if '--require-ready' in sys.argv and missing: sys.exit(1)
