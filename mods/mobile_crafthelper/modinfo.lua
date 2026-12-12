name = "Craft Helper Mobile"
description = "Recipe popup gets 5개 / 최대 buttons that craft one after another until the count or materials run out (the joystick stops it), and a 고정 button that pins the recipe to a bar in the top-left corner. Tap a pinned icon to craft it (or place it) without opening the crafting tabs. Up to six pins, kept between games."
author = "Pocket API6 adaptation"
version = "1.0.0"
forumthread = ""
api_version = 6
dont_starve_compatible = true
reign_of_giants_compatible = true
configuration_options = {
 {name="repeat_count",label="Repeat button count",options={{description="3",data=3},{description="5",data=5},{description="10",data=10}},default=5},
 {name="favorites_bar",label="Pinned recipe bar",options={{description="On",data=true},{description="Off",data=false}},default=true},
}