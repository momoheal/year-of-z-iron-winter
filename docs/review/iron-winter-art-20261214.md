# Iron Winter 场景美术审查

本分支用于远程查看本地 Godot 工程的当前游戏版本。没有合并主分支。

## 本轮美术

- 疗养院、食堂、锅炉房、档案馆的马克思胸像使用同一个视觉比例：59%。台座的原地碰撞、站位、触发及对白不改。
- 四处分别增加旧医疗箱、壶碗托盘、黄铜钥匙串、捆扎档案，各自只作布景，不增加新掩体或交互。素材和来源说明在 `godot_project/art/30_props/review_details/`。
- 审查分支保留此前验收的剧情修复、夜潜提示、步态、CG 和配乐。未带入工作机存档、缓存、调试日志、过程截图或本地安装的引擎。

## 复现

用 Godot 4.7.2 打开 `godot_project/project.godot`，F5 启动。四张夜潜场景的同一处胸像可以比较实际尺寸，或直接运行：

```
godot --headless --path godot_project --import
godot --headless --path godot_project --script res://tests/review_props_smoke.gd
```
