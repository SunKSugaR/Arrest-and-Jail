"""Independent model of ArchiveXL's documented primaryKey=0 named-key aliases.

Contract: cp2077-archive-xl src/App/Extensions/Localization/Extension.cpp,
MergeTextResource. Nonzero numeric keys are NOT registered under secondaryKey.
"""
def fnv(text, bits):
    value, prime = (2166136261, 16777619) if bits == 32 else (14695981039346656037, 1099511628211)
    for byte in text.encode('utf-8'):
        value = ((value ^ byte) * prime) & ((1 << bits) - 1)
    return value


def merge(rows, index=None, fallback=False):
    index = {} if index is None else index
    for row in rows:
        primary = int(row['primaryKey'])
        keys = (primary,) if primary else (fnv(row['secondaryKey'], 32), fnv(row['secondaryKey'], 64))
        for key in keys:
            if not fallback or key not in index:
                index[key] = row['femaleVariant']
    return index
