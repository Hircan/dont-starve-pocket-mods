name = "Mobile Pause Position"
description = "Moves Pocket's original pause button beside the day clock or weather display. Preserves native artwork, size, pause behavior and touch input; avoids the Mobile Minimap panel."
author = "Pocket API6 adaptation"
version = "1.0.1"
forumthread = ""
api_version = 6
dont_starve_compatible = true
reign_of_giants_compatible = true
configuration_options = {
 {name="target",label="Place beside",options={{description="Day / night clock (left)",data="clock"},{description="Weather / temperature (left)",data="weather"}},default="clock"},
 {name="offset_x",label="Horizontal adjustment",options={{description="Left 80",data=-80},{description="Left 40",data=-40},{description="Default",data=0},{description="Right 40",data=40},{description="Right 80",data=80}},default=0},
 {name="offset_y",label="Vertical adjustment",options={{description="Down 80",data=-80},{description="Down 40",data=-40},{description="Default",data=0},{description="Up 40",data=40},{description="Up 80",data=80}},default=0},
}
