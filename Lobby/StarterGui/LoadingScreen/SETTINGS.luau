local settings = {}

--[[
   _____       .___             __  .__              
  /  _  \    __| _/____   _____/  |_|__|__  __ ____  
 /  /_\  \  / __ |/ __ \ /    \   __\  \  \/ // __ \ 
/    |    \/ /_/ \  ___/|   |  \  | |  |\   /\  ___/ 
\____|__  /\____ |\___  >___|  /__| |__| \_/  \___  >
        \/      \/    \/     \/                   \/ 
        
 Hi there, welcome to the settings file. Feel free to play around with these until your loading screen looks just right.
 
 Thanks,
 The Adentive team
 
  .___                 __                        __  .__                      
|   | ____   _______/  |________ __ __   _____/  |_|__| ____   ____   ______
|   |/    \ /  ___/\   __\_  __ \  |  \_/ ___\   __\  |/  _ \ /    \ /  ___/
|   |   |  \\___ \  |  |  |  | \/  |  /\  \___|  | |  (  <_> )   |  \\___ \ 
|___|___|  /____  > |__|  |__|  |____/  \___  >__| |__|\____/|___|  /____  >
         \/     \/                          \/                    \/     \/ 
         
 1. Drag the ScreenGUI called LoadingScreen into StarterGui
 2. Make sure it contains the following files: LoadingHandler, SETTINGS, LoadingScreen
 3. Make sure you enabled the ScreenGUI called LoadingScreen
 	
]]--

settings.title = "The ZloxRooms" -- CHANGE THIS TO YOUR TITLE
settings.loading = "No-Clipping Into Level 0" -- CHANGE THIS TO YOUR SUBTITLE
settings.completed = "Assets Loaded" -- CHANGE THIS TO THE TEXT YOU WANT TO SHOW ONCE THE GAME IS LOADED
settings.hint = "if you hear it, don't look back." -- SMALL EERIE LINE AT THE BOTTOM OF THE SCREEN
settings.minDisplayTime = 3 -- MINIMUM SECONDS THE LOADING SCREEN STAYS VISIBLE
settings.fadeOutAnimTime = 0.8 -- TIME FOR THE UI TO FADE OUT ONCE LOADING IS COMPLETE
settings.waitTime = 1.5 -- DELAY BETWEEN LOADING FINISHING AND FADE OUT STARTING

return settings
