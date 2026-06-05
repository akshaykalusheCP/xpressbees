({
    init: function(cmp, evt, helper) {
        var myPageRef = cmp.get("v.pageReference");
        var selectedServiceData = myPageRef.state.c__selectedServiceData;
        var templateforwhom = myPageRef.state.c__templateforwhom;
        var selectedValuesServiceType = myPageRef.state.c__selectedValuesServiceType;
        cmp.set("v.templateforwhom", templateforwhom);
        cmp.set("v.selectedValuesServiceType", selectedValuesServiceType);
        var mapData = new Map();
        for (var index in selectedServiceData) {
        mapData.set(index,selectedServiceData[index]);
        } 
        cmp.set("v.selectedServiceData", mapData);
    }
})