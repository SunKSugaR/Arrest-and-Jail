"""Check TweakXL item definitions and restriction clone sources in the installed TweakDB.

This checks data contracts, not CET execution, item spawning or localization loading.
The binary layout follows WolvenKit's TweakDBReader (header / flat type pools).
"""
import argparse
import hashlib
import json
import re
import struct
import sys
import zlib
from pathlib import Path
from release import ROOT, DEFAULT_GAME, ITEM_TWEAK

sys.path.insert(0, str(ROOT/'.tools'))
import yaml


def tdbid(name):
    data = name.encode('utf-8')
    return zlib.crc32(data) | (len(data) << 32)


def fnv(name):
    value = 14695981039346656037
    for byte in name.encode():
        value = ((value ^ byte) * 1099511628211) & ((1 << 64)-1)
    return value


def schema(data):
    magic, blob, parser, _, flats, records, queries, _ = struct.unpack_from('<8I', data)
    assert (magic, blob, parser) == (0x0bb1db47, 8, 4), 'Unsupported TweakDB format'
    count = struct.unpack_from('<I', data, flats)[0]
    pools = sorted((struct.unpack_from('<QIII', data, flats+4+i*20) for i in range(count)), key=lambda p:p[3])
    keys = {}
    for i, (kind, value_count, key_count, start) in enumerate(pools):
        end = pools[i+1][3] if i+1 < len(pools) else records
        key_start = end - key_count*12 - 4
        assert start+4 <= key_start <= end
        # Pool headers can retain the pre-compaction count. The reader uses
        # the value count stored at the pool itself, as does WolvenKit.
        value_count = struct.unpack_from('<I', data, start)[0]
        assert struct.unpack_from('<I', data, key_start)[0] == key_count
        for j in range(key_count):
            key, index = struct.unpack_from('<QI', data, key_start+4+j*12)
            assert index < value_count
            keys[key] = kind
    record_count = struct.unpack_from('<I', data, records)[0]
    assert records+4+record_count*12 == queries
    record_ids = {struct.unpack_from('<Q', data, records+4+i*12)[0] for i in range(record_count)}
    return keys, record_ids


def check_flat(value, kind, record_exists):
    if kind.startswith('array:'):
        return isinstance(value, list) and all(check_flat(v, kind[6:], record_exists) for v in value)
    if kind == 'Bool':
        return type(value) is bool
    if kind == 'Float':
        return type(value) in (int, float)
    if not isinstance(value, str):
        return False
    if kind == 'TweakDBID':
        return record_exists(value)
    if kind == 'gamedataLocKeyWrapper':
        return bool(re.fullmatch(r'LocKey#[0-9]+', value))
    return kind in ('CName', 'String', 'raRef:CResource')


def check_item_contract(records):
    # Keep the shipped IDs and behavior when changing how these records are authored.
    cuff = records['Items.AAJHandcuffs']
    assert cuff['$base'] == 'Items.Glasses_01_basic_01'
    assert cuff['placementSlots'] == ['AttachmentSlots.AAJHandcuffs']
    assert cuff['equipArea'] == 'EquipmentArea.Quest' and cuff['itemType'] == 'ItemType.Gen_Misc'
    assert cuff['isGarment'] is False and cuff['useHeadgearGarmentAggregator'] is False
    for flat in ('OnEquip', 'OnAttach', 'OnLooted', 'equipPrereqs', 'appearanceSuffixes',
                 'visualTags', 'statModifiers', 'statModifierGroups'):
        assert cuff[flat] == [], flat
    key = records['Items.AAJHandcuffKey']
    assert key['$base'] == 'Items.AAJHandcuffs' and key['placementSlots'] == []
    assert records['AttachmentSlots.AAJHandcuffs']['entitySlotName'] == cuff['entityName'] == 'aaj_handcuffs'
    for item, price, category, icon, buy, sell, text_id in (
            ('AAJHandcuffs', 'Handcuff', 'Clothing', 'handcuffs', 500, 80, 812400900001),
            ('AAJHandcuffKey', 'HandcuffKey', 'General', 'handcuff_key', 250, 40, 812400900003)):
        props = cuff | records['Items.'+item]
        assert props['tags'] == [item] and props['itemCategory'] == 'ItemCategory.'+category
        assert props['objectActions'] == ['ItemAction.Drop'] and props['iconPath'] == item
        assert props['displayName'] == f'LocKey#{text_id}' and props['localizedDescription'] == f'LocKey#{text_id+1}'
        assert records['AAJ.'+price+'VendorItem']['item'] == 'Items.'+item
        ui = records['UIIcon.'+item]
        assert ui['atlasPartName'] == icon and ui['atlasResourcePath'] == r'aaj\restraints\inventory_icons.inkatlas'
        for flat, amount in (('buyPrice', buy), ('sellPrice', sell)):
            name = 'AAJ.'+price+flat[0].upper()+flat[1:]
            assert props[flat] == [name]
            assert records[name] == {'$type':'ConstantStatModifier', 'statType':'BaseStats.Price',
                                     'modifierType':'Additive', 'value':amount}
    mask = records['Items.AAJBlindfold']
    assert mask['$base'] == 'Items.Visor_02_basic_01'
    assert mask['displayName'] == 'LocKey#812400900005' and mask['localizedDescription'] == 'LocKey#812400900006'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--game', type=Path, default=DEFAULT_GAME)
    args = parser.parse_args()
    data = (args.game/'r6/cache/tweakdb.bin').read_bytes()
    fields, records = schema(data)
    types = {fnv(kind):kind for base in ('Bool', 'String', 'CName', 'TweakDBID', 'Float', 'gamedataLocKeyWrapper', 'raRef:CResource')
             for kind in (base, 'array:'+base)}
    source = ROOT/ITEM_TWEAK
    definitions = yaml.safe_load(source.read_text(encoding='utf-8'))
    check_item_contract(definitions)
    # Vanilla examples supply the native flat schema for $type declarations.
    examples = {'ConstantStatModifier': 'Price.BasePrice', 'VendorItem': 'Vendors.Market_inline0',
                'AttachmentSlot': 'AttachmentSlots.Chest'}
    origins = {}
    checked = {}

    def exists(name):
        return name in definitions or tdbid(name) in records

    def field_type(name):
        record, field = name.rsplit('.', 1)
        source_flat = origins.get(record, record)+'.'+field
        assert tdbid(source_flat) in fields, f'Unknown source flat {source_flat}; field names are case-sensitive'
        kind = types[fields[tdbid(source_flat)]]
        checked[name] = kind
        return kind

    for name, props in definitions.items():
        base = props['$base'] if '$base' in props else examples[props['$type']]
        # A custom base must already have been defined before the clone.
        origins[name] = origins.get(base, base)
        assert tdbid(origins[name]) in records, f'Missing clone or schema source {base}'
        for field, value in props.items():
            if field in ('$type', '$base'):
                continue
            kind = field_type(name+'.'+field)
            assert check_flat(value, kind, exists), f'{name}.{field} expects {kind}, got {value!r}'

    restriction_source = ROOT/'r6/scripts/ArrestAndJail/RestrictionRecords.reds'
    clone_pairs = re.findall(r'this\.Configure\(t"([^"]+)",\s*t"([^"]+)"\)',
                             restriction_source.read_text(encoding='utf-8'))
    names = ('NoCombat', 'NoWeapons', 'NoCyberware', 'NoGrenadeOrGadget', 'NoScanning')
    assert sorted(clone_pairs) == sorted(('AAJ.Prison'+n, 'GameplayRestriction.'+n) for n in names)
    for _, base in clone_pairs:
        assert exists(base), f'Missing vanilla restriction {base}'
        assert field_type(base+'.savable') == 'Bool'
        assert field_type(base+'.gameplayTags') == 'array:CName'

    assert field_type('Vendors.Market.vendorType') == 'TweakDBID'
    assert field_type('Vendors.Market.itemStock') == 'array:TweakDBID'
    assert field_type('Items.AAJBlindfold.placementSlots') == 'array:TweakDBID'
    assert all(exists(name) for name in ('VendorType.Market', 'VendorType.Junk', 'AttachmentSlots.Eyes'))
    assert not check_flat('AAJ Handcuffs', field_type('Items.AAJHandcuffs.displayName'), exists)
    for field in ('onEquip', 'onAttach'):
        assert tdbid(origins['Items.AAJHandcuffs']+'.'+field) not in fields
    sources = (source, restriction_source, ROOT/'r6/scripts/ArrestAndJail/ItemRecords.reds',
               ROOT/'r6/scripts/ArrestAndJail/HandcuffSlots.reds', Path(__file__))
    report = {'status':'passed', 'runtime_verified':False, 'database_sha256':hashlib.sha256(data).hexdigest(),
              'flat_types':checked, 'sources':{p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest()
                                              for p in sources}}
    output = ROOT/'build/handcuffs/record-validation.json'
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, indent=2), encoding='utf-8')
    print(f'TweakXL records: {len(definitions)} item/slot/icon/price/stock definitions, '
          f'{len(clone_pairs)} restriction sources and {len(checked)} flat names/types checked.')


if __name__ == '__main__':
    main()
