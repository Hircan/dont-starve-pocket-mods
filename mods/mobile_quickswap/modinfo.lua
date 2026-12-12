name = "Quick Swap Mobile"
description = "A round button beside the action buttons. Tap: swap to the next item for the chosen equip slot, or eat the food closest to spoiling (never food that costs health or sanity). Hold and drag: radial wheel to choose hands, body, head, back, neck or food. Swaps that would drop an item are refused."
author = "Pocket API6 mods"
version = "1.0.0"
forumthread = ""
api_version = 6
dont_starve_compatible = true
reign_of_giants_compatible = true
configuration_options = {
 {name="language",label="Language / 언어",options={{description="한국어",data="KO"},{description="English",data="EN"}},default="KO"},
 {name="offset_x",label="Move left-right / 좌우 위치",options={{description="-120",data=-120},{description="-60",data=-60},{description="0",data=0},{description="+60",data=60}},default=0},
 {name="offset_y",label="Move up-down / 상하 위치",options={{description="-60",data=-60},{description="0",data=0},{description="+60",data=60},{description="+120",data=120}},default=0},
 {name="scale",label="Size / 크기",options={{description="80%",data=.8},{description="100%",data=1},{description="120%",data=1.2}},default=1},
}
