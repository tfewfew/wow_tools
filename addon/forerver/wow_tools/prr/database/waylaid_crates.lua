WoWTools.prr.RegisterSource(function(...)
-- Bundle quantities from the WoW Forever item tooltips and base turn-in rewards.
-- https://www.wowhead.com/forever/item=248711/waylaid-crate-artisan-fabrics
-- Each bundle is [material item ID, quantity].

local ADDON, ns = ...
ns.Database = ns.Database or {}

ns.Database.WaylaidCrates = ns.json.decode([==[
[
  {"itemID": 248682, "favor": 5, "bundles": [[2447, 20], [765, 20], [2449, 10], [785, 10], [2450, 10]]},
  {"itemID": 248683, "favor": 5, "bundles": [[2770, 20], [2771, 20]]},
  {"itemID": 248684, "favor": 5, "bundles": [[2589, 40], [2318, 20]]},
  {"itemID": 248685, "favor": 5, "bundles": [[10940, 20], [10939, 4], [10978, 6], [11084, 2]]},
  {"itemID": 248686, "favor": 10, "bundles": [[3820, 10], [2453, 10], [3355, 10], [3369, 10], [3356, 10]]},
  {"itemID": 248687, "favor": 10, "bundles": [[2775, 10], [2772, 20]]},
  {"itemID": 248688, "favor": 10, "bundles": [[2592, 20], [4306, 40], [2319, 20]]},
  {"itemID": 248689, "favor": 10, "bundles": [[11083, 20], [11082, 4], [11138, 6], [11139, 2]]},
  {"itemID": 248690, "favor": 15, "bundles": [[3357, 20], [3818, 10], [3821, 10], [3358, 10]]},
  {"itemID": 248691, "favor": 15, "bundles": [[3819, 10], [4625, 10], [8831, 20], [8836, 10]]},
  {"itemID": 248692, "favor": 15, "bundles": [[2776, 10], [3858, 20]]},
  {"itemID": 248693, "favor": 15, "bundles": [[4338, 40], [4234, 20]]},
  {"itemID": 248694, "favor": 15, "bundles": [[11137, 20], [11135, 4], [11177, 6], [11178, 2]]},
  {"itemID": 248695, "favor": 20, "bundles": [[13464, 10], [8838, 20], [8839, 10], [8845, 10], [8846, 10]]},
  {"itemID": 248696, "favor": 20, "bundles": [[13463, 20], [13465, 20], [13466, 20], [13467, 20]]},
  {"itemID": 248697, "favor": 20, "bundles": [[7911, 10], [10620, 20], [11370, 20]]},
  {"itemID": 248698, "favor": 20, "bundles": [[14047, 40], [4304, 20], [8170, 20]]},
  {"itemID": 248699, "favor": 20, "bundles": [[11176, 20], [11175, 4], [14343, 6], [14344, 2]]},
  {"itemID": 248702, "favor": 10, "bundles": [[4231, 2], [2996, 20]]},
  {"itemID": 248703, "favor": 10, "bundles": [[2840, 20], [3576, 20], [2841, 10]]},
  {"itemID": 248704, "favor": 10, "bundles": [[4359, 16], [4361, 16], [4363, 4]]},
  {"itemID": 248705, "favor": 20, "bundles": [[2997, 6], [4305, 10], [4233, 2]]},
  {"itemID": 248706, "favor": 20, "bundles": [[2842, 10], [3575, 20]]},
  {"itemID": 248707, "favor": 20, "bundles": [[4371, 8], [4375, 7], [4382, 4], [10558, 45]]},
  {"itemID": 248708, "favor": 30, "bundles": [[4339, 8], [4236, 2]]},
  {"itemID": 248709, "favor": 30, "bundles": [[3860, 20], [3859, 15], [3577, 10]]},
  {"itemID": 248710, "favor": 30, "bundles": [[4387, 8], [10559, 5], [10560, 12], [10561, 5]]},
  {"itemID": 248711, "favor": 40, "bundles": [[14048, 8], [8172, 2]]},
  {"itemID": 248712, "favor": 40, "bundles": [[11371, 2], [6037, 10], [12359, 20]]},
  {"itemID": 248713, "favor": 40, "bundles": [[15994, 5], [18631, 5], [16000, 2]]}
]
]==])
end)
