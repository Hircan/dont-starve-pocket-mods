name = "Geometric Place Mobile"
description = "While planting or building, the preview snaps to an even grid and dots round it show where the next ones fit (green) or not (red), so rows of saplings, berry bushes, pinecones or structures come out evenly spaced. Auto spacing uses exactly the room the game needs between neighbours. Walls and turf keep the game's own grid; Action Queue's area placement is left alone."
author = "Pocket API6 adaptation"
version = "1.0.0"
forumthread = ""
api_version = 6
dont_starve_compatible = true
reign_of_giants_compatible = true
configuration_options = {
 {name='grid',label='격자 간격',options={{description='자동 (필요 간격)',data='auto'},{description='0.5',data=.5},{description='1',data=1},{description='2',data=2},{description='끄기',data=0}},default='auto'},
 {name='markers',label='격자 점 표시',options={{description='켜기',data=true},{description='끄기',data=false}},default=true},
 {name='range',label='점 범위',options={{description='좁게 (5x5)',data=2},{description='기본 (7x7)',data=3},{description='넓게 (9x9)',data=4}},default=3},
}
