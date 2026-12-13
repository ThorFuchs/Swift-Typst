// Inline code and a fenced code block with built-in syntax highlighting.
#set page(width: 12cm, height: auto, margin: 8mm)

= A first script

Call `greet("Ada")` to print a greeting:

```python
def greet(name: str) -> None:
    """Say hello politely."""
    print(f"Hello, {name}!")

greet("Ada")
```
