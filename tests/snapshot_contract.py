"""Run the shipped snapshot method bodies with the Lua adapter and fake quests.

Only the small expression subset used by SentenceSnapshot.reds is mapped here.
The normal offline compiler checks the engine signatures and field types.
"""
import re


def load_snapshot_methods(lua, source):
    for name, body in re.findall(r'public class (\w+) extends IScriptable \{(.*?)\n\}', source, re.S):
        lua.execute(f'{name} = {{}}')
        methods = re.findall(r'  (?:public|private) (static )?func (\w+)\(([^)]*)\)[^{]*\{(.*?)\n  \}', body, re.S)
        for static, method, params, code in methods:
            args = [param.split(':')[0].strip() for param in params.split(',')]
            if not static:
                args.insert(0, 'this')
            code = re.sub(r'\blet (\w+) = ', r'local \1 = ', code)
            code = re.sub(r'new (\w+)\(\)', r'NewObject("\1")', code)
            code = re.sub(r'\bn"', '"', code)
            code = code.replace('!=', '~=').replace('!', 'not ').replace('||', ' or ')
            code = code.replace('null', 'nil').replace(' + ', ' .. ')
            code = re.sub(r'\b(quests|player|this)\.(\w+)\(', r'\1:\2(', code)
            code = code.replace('{', 'then').replace('}', 'end')
            lua.execute(f'function {name}.{method}({", ".join(args)})\n{code}\nend')
