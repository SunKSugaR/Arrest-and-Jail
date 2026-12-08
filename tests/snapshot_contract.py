"""Run the shipped sentence and sleep method bodies with fake game services.

Only the small expression subset used by the tested scripts is mapped here.
The normal offline compiler checks the engine signatures and field types.
"""
import re


def load_snapshot_methods(lua, source):
    for name, body in re.findall(r'public (?:abstract )?class (\w+)(?: extends (?:IScriptable|ScriptableSystem))? \{(.*?)\n\}', source, re.S):
        lua.execute(f'{name} = {{}}')
        methods = re.findall(r'  (?:public|private) (static )?func (\w+)\(([^)]*)\)[^{]*\{(.*?)\n  \}', body, re.S)
        for static, method, params, code in methods:
            args = [param.split(':')[0].strip() for param in params.split(',') if param.strip()]
            if not static:
                args.insert(0, 'this')
            code = re.sub(r'(?m)^\s*//[^\n]*', '', code)
            code = re.sub(r'\blet (\w+) = ', r'local \1 = ', code)
            code = re.sub(r'new (\w+)\(\)', r'NewObject("\1")', code)
            code = re.sub(r'\b[nr]"', '"', code)
            code = code.replace('!=', '~=').replace('!', 'not ').replace('||', ' or ').replace('&&', ' and ')
            code = code.replace('null', 'nil').replace('prefix + ', 'prefix .. ')
            code = re.sub(r'(this\.\w+) ([+-])= ([^;]+);', r'\1 = \1 \2 \3;', code)
            code = re.sub(r'\b(\d+)u\b', r'\1', code)
            code = code.replace('new Vector4(', 'Vector4.new(').replace('Cast<Float>(', '(').replace('Cast<Int32>(', '(')
            code = code.replace(').Teleport(', '):Teleport(').replace(').QueueRequest(', '):QueueRequest(')
            code = code.replace(').GetHeatStageAsInt(', '):GetHeatStageAsInt(')
            code = re.sub(r'\b(quests|player|this|time|bridge|custody|prevention|system|entity|scan|probe|world)\.(\w+)\(', r'\1:\2(', code)
            code = re.sub(r'for (\w+) in ([^\n{]+?) \{', r'for _, \1 in ipairs(\2) do', code)
            code = re.sub(r'let (\w+): EntityID;', r'local \1 = 0;', code)
            code = re.sub(r'}\s*else\s*{', 'else', code)
            code = code.replace('{', 'then').replace('}', 'end')
            code = code.replace('let rotation: EulerAngles;', 'local rotation = {};')
            lua.execute(f'function {name}.{method}({", ".join(args)})\n{code}\nend')
