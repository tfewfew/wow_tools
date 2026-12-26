# Changelog

## 1.3.5

### Fixed
- **Wrong item bought through the "how many?" dialog:** searching or changing a filter while it was open could put another item in its slot, and confirming bought that one. The dialog now closes, as it does when you turn the page.
- **Typing in the search box with that dialog open** moved your character and opened windows, because the dialog takes all keys. Clicking the search box now closes the dialog.
- **Items no longer move under your cursor while you buy.** With "In stock" or "Affordable" on, buying the last piece made the next item slide into its place, and a second click bought it. Items now stay where they are until you change a filter or the search.
- **Leatrix Plus** (1.60.38 and newer): its "Sell junk automatically" is detected again. Leatrix no longer lets other addons add exclusions, so it **does sell grey items on your Never sell list**. The options page says so, a chat message warns you once per session, and the option to copy items to Leatrix is gone. Items copied there earlier stay in Leatrix's list.
- **Automatic selling** no longer depends on the merchant window being drawn first, which could end it with "No junk items found to sell."
- **The sale summary** only counts items that were really sold. Sales the server drops are tried again, and items that couldn't be sold are reported.
- **Broken items**, and items that can still be returned for a refund, are not sold. An item bought back during a sale isn't sold again.
- **EllesmereUI's "Show As List"** on WoW Forever: no more errors. Our search box and filters are hidden there, since that list has its own search.
- **Ctrl+F** works as your own key binding again if you close a vendor during combat. The search shortcut is off in combat.

## 1.3.4

### Added
- **Ctrl+F** puts the cursor in the merchant window's search box (and selects the text, so typing starts a new search). Only while the merchant window is open: any other Ctrl+F binding works again once it closes. Can be turned off under Merchant window.
- **Focus search when opening a vendor** option (Merchant window section, off by default): start typing as soon as the vendor opens. While the box has the cursor, keys type into it; Enter or Escape leaves it.
- **Open the filter panel when opening a vendor** option (Filters section, off by default). Escape still closes the panel together with the merchant window.

## 1.3.3

### Added
- **Window scale** option (Merchant window section, 50–150%): makes the merchant window smaller or bigger without changing the game's UI scale. The Filters panel scales with it. At 100% the window's scale is left alone, so addons that scale it themselves keep working.

## 1.3.2

### Fixed
- **Item IDs that don't exist** (a typo in `/bvu wl`, or an item removed from the game) no longer make the lists refresh over and over. They show as "Unknown item" and can be removed. `/bvu wl` and `/bvu bl` now say so when an ID doesn't exist or isn't an item.
- **Escape after closing a vendor** with the Filters panel open opens the game menu right away again. The panel now starts closed at every vendor.
- **Vendors that swap their items while the window is open** (the class filter): search and filters use the items shown, not the previous ones.
- An item that was still loading when the vendor opened no longer stays hidden by a category filter.
- The lists button no longer depends on the Sell Junk button being there.
- **Leatrix Plus:** copying Never Sell items stops at the size limit of Leatrix's exclusions box instead of cutting an item ID short.

### Improved
- Opening a vendor does less work with Leatrix Plus installed and its "Sell junk automatically" off.
- Dragging a slider in the settings only redraws the vendor window when the value changes.
- Filters do less work per vendor item.

## 1.3.1

### Fixed
- **Items that finish loading while a vendor is open** no longer recolor the wrong items. Names and borders now stay correct when filtering or hiding search results, and the quality border settings keep applying.
- **Filtered items and hidden search results** now look the same as in the normal vendor window:
  - The quest "!" mark shows on the right item.
  - Prices you can't afford are gray.
  - Prices no longer lose their silver and copper.
  - Items you can't buy are red, and heirlooms you already own are dimmed.
- **Currency containers** show the container's name, icon and amount. Search and the "In stock" filter use them too.

## 1.3

### Fixed
- **Leatrix Plus integration works again.** Better Vendor UI couldn't find Leatrix's exclusions box in current Leatrix versions. With "Sell junk automatically" on in Leatrix:
  - Grey items on your **Never Sell** list are now protected from Leatrix.
  - Items on your **Always Sell** list are now sold when you open a vendor (hold Shift to skip).
  - The settings page shows the correct Leatrix status.
- **Items that cost a currency, while filtering or hiding search results:** they show their real cost again and ask for confirmation before you buy.
- **Filtered items:** names use the right quality color, the currency sits in the right place, and the non-refundable warning belongs to the item shown.
- **Rows setting:** raising it with a vendor open no longer leaves new slots missing.
- **Always Sell** now includes the reagent bag.
- **Vendors that refuse a sale** (or the gold cap) stop the selling with the reason, instead of reporting a sale that didn't happen.
- **Dim strength 0:** invisible items can no longer be clicked and bought by accident.
- A new vendor's first draw no longer uses the previous vendor's items when search or filters are kept between vendors.

### Improved
- **Always Sell / Never Sell lists** scroll when they don't fit, stay sorted by name, and close with Escape. Opened without a vendor, the window appears in the middle of the screen.
- **Filters kept from another vendor** stay listed with a count of 0, so you can uncheck them.
- **Equip slot filters** no longer list Chest and Ranged twice.
- Much smaller addon icon (12.6 MB down to about 12 KB).

## 1.2

### Fixed
- The Next button and page number no longer overlap on a widened vendor window: Next sits at the right edge and the page number is centred.

## 1.1

### New: EllesmereUI support
- **Junk selling follows your lists:** with EllesmereUI Bags' Junk Marker on, EllesmereUI's Auto Sell Junk and its Sell Junk button:
  - Skip items on your **Never Sell** list. They also lose the junk badge and leave the Junk category.
  - Sell items on your **Always Sell** list. They also show in the Junk category.
- **Without the Junk Marker,** Better Vendor UI sells your Always Sell items when you open a vendor (hold Shift to skip). EllesmereUI then sells every grey item, so Never Sell items can't be protected; the settings page tells you when this is the case.
- **"Show As List" merchant view:**
  - Filters and search work on EllesmereUI's list.
  - Better Vendor UI keeps the default window width there, since the list draws the items itself.
  - The Rows setting still makes the window taller.
- **New EllesmereUI section in the settings,** with a status line and two options:
  - EllesmereUI never sells Never Sell items
  - EllesmereUI sells Always Sell items too

### New: EllesmereUI look
Better Vendor UI now follows your EllesmereUI theme (EUI or Modern, accent color included):
- The **Filters panel** and the **Always Sell / Never Sell lists window**
- **Chat messages** use your accent color

With EllesmereUI's merchant window skin on, also:
- The **search box** and the **buttons** next to it
- **Every grid slot past the first 12**, so a larger grid matches EllesmereUI's tiles

You can turn this off in EllesmereUI: Blizzard Skins+ → Window Skins → Third-Party Addons → BetterVendorUI.

### Improved
- Better Vendor UI's own auto-sell turns off while EllesmereUI sells junk automatically, so items aren't sold twice.
- The widened bottom bar no longer shows through EllesmereUI's merchant skin.
