"""Check native restriction clone sources and Lua handcuff flats in the installed TweakDB.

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
from release import ROOT, DEFAULT_GAME

sys.path.insert(0, str(ROOT/'.tools'))
from lupa.luajit21 import LuaRuntime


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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--game', type=Path, default=DEFAULT_GAME)
    args = parser.parse_args()
    path = args.game/'r6/cache/tweakdb.bin'
    data = path.read_bytes()
    fields, records = schema(data)
    types = {fnv(kind):kind for base in ('Bool', 'String', 'CName', 'TweakDBID', 'Float', 'gamedataLocKeyWrapper', 'raRef:CResource')
             for kind in (base, 'array:'+base)}
    origins = {}
    checked = {}

    def exists(name):
        return name in origins or tdbid(name) in records

    def clone(target, source):
        assert exists(source), f'Missing clone source {source}'
        origins[target] = origins.get(source, source)
        return True

    # Records created at runtime take their flat schema from a vanilla example.
    examples = {'gamedataConstantStatModifier_Record': 'Price.BasePrice',
                'gamedataVendorItem_Record': 'Vendors.Market_inline0'}

    def create(target, kind):
        assert kind in examples, f'Unexpected created record type {kind}'
        assert not exists(target), f'{target} already exists'
        assert exists(examples[kind])
        origins[target] = examples[kind]
        return True

    def field_type(name):
        record, field = name.rsplit('.', 1)
        source = origins.get(record, record)+'.'+field
        assert tdbid(source) in fields, f'Unknown source flat {source}; field names are case-sensitive'
        kind = types[fields[tdbid(source)]]
        checked[name] = kind
        return kind

    restriction_source = ROOT/'r6/scripts/ArrestAndJail/RestrictionRecords.reds'
    clone_pairs = re.findall(r'this\.Configure\(t"([^"]+)",\s*t"([^"]+)"\)',
                             restriction_source.read_text(encoding='utf-8'))
    names = ('NoCombat', 'NoWeapons', 'NoCyberware', 'NoGrenadeOrGadget', 'NoScanning')
    assert sorted(clone_pairs) == sorted(('AAJ.Prison'+n, 'GameplayRestriction.'+n) for n in names)
    for _, base in clone_pairs:
        assert exists(base), f'Missing vanilla restriction {base}'
        assert field_type(base+'.savable') == 'Bool'
        assert field_type(base+'.gameplayTags') == 'array:CName'

    lua = LuaRuntime(unpack_returned_tuples=True)
    mod = ROOT/'bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail'
    lua.globals().AAJ_MOD_PATH = mod.as_posix()
    lua.execute('package.path = AAJ_MOD_PATH .. "/?.lua;" .. package.path')
    lua.globals().record_exists = exists
    lua.globals().clone_record = clone
    lua.globals().create_record = create
    lua.globals().field_type = field_type
    lua.execute('''
        CName={new=function(value)return {redType='CName',value=value}end}
        ResRef={FromString=function(value)return {redType='raRef:CResource',value=value}end}
        TweakDBID={new=function(value,suffix)
            if suffix then return value..suffix end
            assert(record_exists(value),'Missing referenced record: '..value)
            return {redType='TweakDBID',value=value}
        end}
        LocKey=function(value)
            assert(type(value)=='number' and value>0 and value<2^53 and value==math.floor(value))
            return {redType='gamedataLocKeyWrapper',value=value}
        end
        local function matches(value,kind)
            if kind:sub(1,6)=='array:' then
                if type(value)~='table' or value.redType then return false end
                for _,entry in ipairs(value) do if not matches(entry,kind:sub(7)) then return false end end
                return true
            end
            if kind=='String' then return type(value)=='string' end
            if kind=='Bool' then return type(value)=='boolean' end
            if kind=='Float' then return type(value)=='number' end
            return type(value)=='table' and value.redType==kind
        end
        TweakDB={GetRecord=function(_,name)return record_exists(name)end,
            CloneRecord=function(_,target,source)return clone_record(target,source)end,
            CreateRecord=function(_,target,kind)return create_record(target,kind)end,
            -- Vendor iteration is runtime data; the flat types are asserted below.
            GetRecords=function()return {}end,GetFlat=function()return nil end,
            SetFlat=function(_,name,value)
                local kind=field_type(name)
                assert(matches(value,kind),'Wrong value type for '..name..'; expected '..kind)
                return true
            end}
    ''')
    source = ROOT/'bin/x64/plugins/cyber_engine_tweaks/mods/arrest_and_jail/modules/handcuff_item.lua'
    source_text = source.read_text(encoding='utf-8')
    # Negative controls reproduce both real defects against the same native
    # schema, so this validator cannot silently accept another permissive mock.
    for bad_text, expected in (
        (source_text.replace('displayName=LocKey(812400900001)', "displayName='AAJ Handcuffs'"), 'displayName'),
        (source_text.replace('OnEquip={}', 'onEquip={}'), 'onEquip'),
        (source_text.replace('OnAttach={}', 'onAttach={}'), 'onAttach'),
    ):
        assert bad_text != source_text
        ok, error = lua.execute(bad_text).registerRecords()
        assert not ok and expected in str(error), (expected, error)
    # Keys stock vendors by these flats; their types must match the Lua values.
    assert field_type('Vendors.Market.vendorType') == 'TweakDBID'
    assert field_type('Vendors.Market.itemStock') == 'array:TweakDBID'
    item = lua.execute(source_text)
    for _ in range(2):
        ok, error = item.registerRecords()
        assert ok, error
    report = {'status':'passed', 'runtime_verified':False, 'negative_controls':['plain text', 'onEquip', 'onAttach'],
              'database_sha256':hashlib.sha256(data).hexdigest(),
              'flat_types':checked, 'sources':{p.relative_to(ROOT).as_posix():hashlib.sha256(p.read_bytes()).hexdigest()
                                             for p in (restriction_source, source, mod/'modules/localization.lua', Path(__file__))}}
    output = ROOT/'build/handcuffs/record-validation.json'
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, indent=2), encoding='utf-8')
    print(f'Restriction and handcuff records: {len(clone_pairs)} native clone sources and {len(checked)} flat names/types checked; Lua item registration and retry passed.')


if __name__ == '__main__':
    main()
