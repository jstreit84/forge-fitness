"""Syntax check for the Swift sources without Xcode. Finds parse errors only, not type errors."""
import pathlib, sys
import tree_sitter_swift
from tree_sitter import Language, Parser

parser = Parser(Language(tree_sitter_swift.language()))
bad = 0
for path in sorted(pathlib.Path(__file__).parent.parent.rglob("*.swift")):
    stack = [parser.parse(path.read_bytes()).root_node]
    while stack:
        node = stack.pop()
        if node.type == "ERROR" or node.is_missing:
            bad += 1
            print(f"{path}:{node.start_point[0] + 1}:{node.start_point[1] + 1}: {node.text.decode()[:90]!r}")
        elif node.has_error:
            stack.extend(node.children)
print("syntax errors:", bad)
sys.exit(bool(bad))
