import { LightningElement,track,api,wire } from 'lwc';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import IMAGES from "@salesforce/resourceUrl/Xpressbees_Logo";
import getTemplateId from '@salesforce/apex/CreatePricingMatrixHelper.getTemplateId';
import getRateCardAddons from '@salesforce/apex/CreatePricingMatrixHelper.getRateCardAddons';
import verifyDiscountForServices from '@salesforce/apex/CreatePricingMatrixHelper.verifyDiscountForServices';
import verifyBaseRateForServices from '@salesforce/apex/CreatePricingMatrixHelper.verifyBaseRateForServices';
import getAllForRateCardAddons from '@salesforce/apex/CreatePricingMatrixHelper.getAllForRateCardAddons';
import getAllFactorBase from '@salesforce/apex/CreatePricingMatrixHelper.getAllFactorBase';
import updateOpp from '@salesforce/apex/CreatePricingMatrixHelper.updateOpp';
import getUserInfo from '@salesforce/apex/CreatePricingMatrixHelper.getUserInfo';
export default class ConditionSelection extends NavigationMixin(LightningElement) {
    @api xpressbessLogo;
    @api selectedServiceDataFromLWC ;
    @api templateforwhomFromLWC;
    @api templateId = ' ';
    @api selectedValuesServiceTypeFromLWC;
    @api selectedServiceData = [];
    @api recordId;
    @track rateDataCard = [];
    @track facorBaseData = [];
    @track mapOfServiceAndAddons ;
    @track PDFSaved = false ;
    @track dynamicdiscountPercentage =0;
    @track finaldiscountPercentage =0;
    @track isCustomRateCard = true;
    @track defaultSelectOptionDefination = [{"Option" : 1,"Category" : [],"CategoryWithoutSelect" : "","selectedCategory" : "",
                                              "actualOptionDefault" : "", "showWithoutSelect" :false,"Local" :"-","Regional" : "-",
                                               "Metro": "-","ROI" : "-","NEJKKER" : "-"}];

    @track columnShow = [{"Condition" : 'Condition 1',"Slab" : [] ,"SlabId" : 'SlabId', "SlabType" : 'SlabType', "RangeFrom" : 'RangeFrom',
                         "RangeTo" : 'RangeTo',"RangeUnits" : 'RangeUnits', "Factor" : 'Factor',"FactorBase" :  'FactorBase', 
                         "showAddRowBotton" : true , "conditionRow" : [{"slabNumber" : "1","showConditionSelection" : true,"Local" :"-",
                         "SlabType" : [] ,"FactorBase" : [],"RangeUnit" :[], "Regional" : "-","Metro": "-","ROI" : "-","NEJKKER" : "-",
                         "validateRangeInput" : true }]  }];

    @track columnShowBlank = [{"Condition" : 'Condition 1',"Slab" : [] ,"SlabId" : '-', "SlabType" : '-', "RangeFrom" : '-',"RangeTo" : '-',
                              "RangeUnits" : '-', "Factor" : '-',"FactorBase" :  'FactorBase' , "showAddRowBotton" : false,
                             "conditionRow" : [{"slabNumber" : "1","SlabType" : [],"FactorBase" : [], "showConditionSelection" : false,"Local" :"-",
                              "Regional" : "-", "Metro": "-","ROI" : "-","NEJKKER" : "-","RangeUnit" :[],"validateRangeInput" : true }]  }];
    
    @track templateDataShow = [{"ServiceName" : " ",
                               "Services" : {"Addon": [] },
                               "Surcharge" : [{"Name" : " "}],
                               "selecteddefaultTemplateData" : [],
                               "actualDefaultDataShow" : [],
                               "maxDefaultCategory" : 1,
                               "showDefaultOptionRemoveBotton" : false,
                               "showDefaultOptionAddBotton" : false,
                               "selectedtemplatetype" :" ",
                               "showZoneSelection" : false,
                               "selectedZones" : [],
                               "showRateCardDefault" : false,
                               "showRateCardCustom" : false,
                               "showLocalZone" : false,
                               "showRegionalZone" : false,
                               "showMetroZone" : false,
                               "showROIZone" : false,
                               "showNEJKKERZone" : false,
                               "weightGroupRangeFrom" : "",
                               "weightGroupRangeTo" : "",
                               "unit" : ""
                            }];

    @track actualTemplateDataShow = [];
    //test
    @track currentDateTime;
     @track userName;
    @track userEmail;
    @track opportunityAccountName;
    @track error;
   // @track inputFields = [{ key: 0, label: 'Input 1', value: '' }];
   @track showFirstInput = false;
   @track showSecondInput = false;
    @track showThirdInput = false;
    @track showFourthInput = false;
    @track showFifthInput = false;
    @track showSixthInput = false;
    @track showSeventhInput = false;
     
     getCurrentDateTime() {
        const now = new Date();
        const options = {
            year: 'numeric',
            month: 'numeric',
            day: 'numeric',
            hour: '2-digit',
            minute: '2-digit',
            timeZoneName: 'short'
        };
        this.currentDateTime = now.toLocaleString(undefined, options);
    }
       @wire(getUserInfo, { opportunityId: '$recordId' })
    wiredUserInfo({ error, data }) {
        if (data) {
            this.userName = data.Name;
            this.userEmail = data.Email;
            this.opportunityAccountName = data.opportunityAccountName;
        } else if (error) {
            this.error = error;
        }
    }
    //test

    get templatetypeoptions() {
        return [
            { label: 'Default Template', value: 'Default' },
            { label: 'Custom Template', value: 'Custom' }
              ];
    }
     get zoneslist() {
       return [
            { label: 'Local', value: 'Local' },
            { label: 'Regional', value: 'Regional' },
            { label: 'Metro', value: 'Metro' },
            { label: 'ROI', value: 'ROI' },
            { label: 'NE/JK/KER', value: 'NE/JK/KER'}
              ];
    }
   getFreshRateDataDefault(){
         this.actualTemplateDataShow.forEach((item)=>{
                  getAllForRateCardAddons({serviceName : item.ServiceName }).then(result => {   
                  item.selecteddefaultTemplateData = Object.keys(result).map(item =>({
                                                                "RateTemplateId":result[item].Name,
                                                                "Condition":result[item].Condition__c,
                                                                "Category" :result[item].Category__c,
                                                                "IsCategorySelected" :false,
                                                                "Type" : result[item].Type__c,
                                                                "SlabType":result[item].Slab_Type__c,
                                                                "SlabMin":result[item].Range_From__c,
                                                                "SlabMax":result[item].Range__c,
                                                                "SlabsUnits":result[item].Range_Units__c,
                                                                "Factor" : result[item].Factor__c ,
                                                                 "FactorUnit" : result[item].Range_Units__c ,
                                                                 "FactorBase" : result[item].Factor_Base__c ,
                                                                 "Unit" : result[item].Condition_Type__c,
                                                                 "Local" : result[item].Local__c ,
                                                                 "Regional" : result[item].Regional__c ,
                                                                 "Metro" : result[item].Metro__c ,
                                                                 "ROI" : result[item].ROI__c,
                                                                 "NEJKKER" : result[item].JK_NE_Ker__c
                                                                  }))
                                    }).catch(error => {
                                           console.error('Error in fetching the rate'+error);
                                    })
     
         })
    }

  getFreshRateDataCustom(currentServiceName){
     getRateCardAddons({serviceName : currentServiceName }).then(result => {
                                    this.rateDataCard = Object.keys(result).map(item =>({ "Local" : result[item].Local__c ,
                                                                 "Regional" : result[item].Regional__c ,
                                                                 "Metro" : result[item].Metro__c ,
                                                                 "ROI" : result[item].ROI__c,
                                                                 "NEJKKER" : result[item].JK_NE_Ker__c,
                                                                 "ServiceName" : result[item].Service_Name_lookup__r.Name,
                                                                 "AddonName" : result[item].Name }))
                                    this.rateDataCard.forEach((fetchedItem)=>{
                                     this.actualTemplateDataShow.forEach((item)=>{
                                       if(fetchedItem.ServiceName == item.ServiceName ){
                                         item.Services.Addon.forEach((itemAddon)=>{
                                          if(fetchedItem.AddonName == itemAddon.Name){
                                            itemAddon.column.forEach((itemcol)=>{  
                                               itemcol.conditionRow.forEach((itemCondition)=>{
                                                 itemCondition.Local = fetchedItem.Local;
                                                 itemCondition.Regional = fetchedItem.Regional;
                                                 itemCondition.Metro = fetchedItem.Metro;
                                                 itemCondition.ROI = fetchedItem.ROI;
                                                 itemCondition.NEJKKER = fetchedItem.NEJKKER;
                                             })   
                                         }) 
                                     }
                                 })
                               }
                           }) 
                         })   
                     }).catch(error => {console.error('Error in fetching the rate'+error);}) 
           

    }

    getConditionSlabForDefault(){
        this.actualTemplateDataShow.forEach((currItem)=>{
            currItem.Services.Addon.forEach((itemAddon)=>{
                this.facorBaseData.forEach((currFactor)=>{
                  if(itemAddon.Name == currFactor.Name){
                      itemAddon.column.forEach((itemcol)=>{
                        if(!(itemcol.Slab.includes(currFactor.Slab))){
                            itemcol.Slab.push(currFactor.Slab);}
                                          }) 
                                         }
                                        })
                                       })
                                 })
      
    }

    showErrorWhenSlabNotFound(){
      let factorName = [];
      this.facorBaseData.forEach((item)=>{
                            factorName.push(item.Name);
                          })
                       this.actualTemplateDataShow.forEach((currItem)=>{
                         currItem.Services.Addon.forEach((itemAddon)=>{
                            if(!(factorName.includes(itemAddon.Name))){
                              let messString = 'Please ask your admin to add Slab Condition for  '+itemAddon.Name;
                              this.showToast('Slab Condition Not Found ! ', messString, 'error');
                                                 }
                                              })
                                        })
    }

    getSlabTypeOnCondition(){
      this.actualTemplateDataShow.forEach((currItem)=>{
            currItem.Services.Addon.forEach((itemAddon)=>{
                this.facorBaseData.forEach((currFactor)=>{
                  if(itemAddon.Name == currFactor.Name){
                      itemAddon.column.forEach((itemcol)=>{
                        itemcol.conditionRow.forEach((currCondiRow)=>{
                        if(!(currCondiRow.SlabType.includes(currFactor.SlabType)) && (typeof currFactor.SlabType != "undefined")){
                            currCondiRow.SlabType.push(currFactor.SlabType);}
                                            })
                                          }) 
                                         }
                                        })
                                       })
                                 })
    }
    handleChangeTemplate(event){
        let currService = event.target.dataset.service;
        let currTemplate = event.detail.value;
        if(currTemplate == 'Custom'){
        this.actualTemplateDataShow.forEach((item) =>{
          if(item.ServiceName == currService){
             item.showZoneSelection = true;
             item.showRateCardCustom = true;
             item.showRateCardDefault = false;
             this.getFreshRateDataCustom(currService);
             verifyBaseRateForServices().then((result) =>{
                                          let localMap = new Map();
                                          for (const key of Object.keys(result)) {
                                              localMap.set(key,result[key]); }
                                           let verifyStringBaseRate = localMap.get(currService);
                                               if(verifyStringBaseRate == null){
                                                 alert('Please ask you admin to add Base Rate in Addon Defination for '+currService);}
                                          })
              verifyDiscountForServices().then((result)=>{
                                              let localDisMap = new Map();
                                              for (const key of Object.keys(result)) {
                                                localDisMap.set(key,result[key]); }
                                              let verifyStringDiscount = localDisMap.get(currService);
                                              if(verifyStringDiscount == null){
                                                 alert('Please ask you admin to add Discount in Addon Defination for '+currService); }
                                          })
            }
        })
        this.getConditionSlabForDefault();
        // show error when Slab not found for any Addon
        this.showErrorWhenSlabNotFound();
        }
        else if(currTemplate == 'Default'){
        this.isCustomRateCard = false;
        this.actualTemplateDataShow.forEach((item) =>{
          if(item.ServiceName == currService){
             item.showZoneSelection = true;
             item.showRateCardDefault = true;
             item.showRateCardCustom = false;
             this.getFreshRateDataDefault();
          }
        })
      }
    }

    handleChangeSelectedZones(event){
        let currService = event.target.dataset.service;
        let currSelectedZones =event.detail.value;
        this.actualTemplateDataShow.forEach((item) =>{
            item.selectedZones=[];
            currSelectedZones.forEach((currItem)=>{
            item.selectedZones.push(currItem);
          });
          if(item.ServiceName == currService){
              item.showLocalZone = false;
              item.showRegionalZone = false;
              item.showMetroZone = false;
              item.showROIZone = false;
              item.showNEJKKERZone = false;
            if(currSelectedZones.includes('Local')){
              item.showLocalZone = true;
            }
            if(currSelectedZones.includes('Regional')){
              item.showRegionalZone = true;
            }
            if(currSelectedZones.includes('Metro')){
              item.showMetroZone = true;
            }
            if(currSelectedZones.includes('ROI')){
              item.showROIZone = true;
            }
            if(currSelectedZones.includes('NE/JK/KER')){
              item.showNEJKKERZone = true;
            }
          }
        })
    }
    handleClickSelectAllZones(event){
        let currService = event.target.dataset.service;
        this.actualTemplateDataShow.forEach((currItem) =>{
        if(currService == currItem.ServiceName){
          currItem.selectedZones = ['Local','Regional','Metro','ROI','NE/JK/KER'];
          currItem.showLocalZone = true;
          currItem.showRegionalZone = true;
          currItem.showMetroZone = true;
          currItem.showROIZone = true;
          currItem.showNEJKKERZone = true;
        }
       })      
    }
 
    templateMethod(){
       getTemplateId().then(result => {
                 this.templateId = result; 
        }).catch(error => {
          console.error('Error in fetching the templateId'+error);
        });
       getAllFactorBase().then(result => {   
              this.facorBaseData = Object.keys(result).map(item =>({
                                                                "Name":result[item].Name,
                                                                "Slab":result[item].Slab__c,
                                                                "SlabType":result[item].Slab_Type__c,
                                                                "FactorBase":result[item].Factor_Base__c,
                                                                "RangeUnit" :result[item].Range_Units__c	
                                                                }))
                                                           }).catch(error => {
                                                              console.error('Error in fetching Factor Base'+error);
                                    })
          
        this.selectedServiceDataFromLWC.forEach((currentItem) => {
            let currserviceName = String(currentItem.ServiceName).trim();
            let surchargeString = String(currentItem.Surcharge).trim();
            let addonString = String(currentItem.Addons).trim();
            let discountString = String(currentItem.Discount).trim();
            this.recordId = String(currentItem.objectRecordId).trim();
            let strToBreak ='Base Rate,';
            if(addonString.charAt(addonString.length-1) == ','){
              strToBreak=strToBreak+addonString.slice(0,-1);
            }
            else{
                if(addonString.length == 0){
                  strToBreak = 'Base Rate'  ;
                }
                else{
                strToBreak = strToBreak+addonString;
                }
            }
            if(strToBreak.length !=0){
            if(surchargeString.length != 0){
                strToBreak = strToBreak+','+surchargeString;
              }
            }
            if(!(strToBreak.length == 0)){
              if(discountString == "YES"){
                   if(discountString != null){
                   strToBreak=strToBreak+','+'Discount';  }
                }
            }
            const arrayItem = Array.from(strToBreak.split(',')).filter(function (element) {
                                            return element != null;
                                            });
            this.mapOfServiceAndAddons.set(currentItem.label,arrayItem );}
            
        );
    }

    selectedServiceAddedToActualTemplateDataShow(){
        this.templateDataShow.forEach((item) =>{
            this.selectedServiceDataFromLWC.forEach((itemServiceName) =>{
                let arrayFrom = Array.from(item);
                arrayFrom.ServiceName = itemServiceName.label;
                arrayFrom.weightGroupRangeFrom = itemServiceName.weightGroupRangeFrom;
                arrayFrom.weightGroupRangeTo = itemServiceName.weightGroupRangeTo;
                arrayFrom.unit = itemServiceName.unit;
                arrayFrom.Services = {"Addon": [] };
                arrayFrom.Surcharge = [{"Name" : " "}];
                arrayFrom.selectedZones = [];
                arrayFrom.showDefaultOptionAddBotton = false;
                arrayFrom.showDefaultOptionRemoveBotton = false;
                arrayFrom.actualDefaultDataShow=[{"Option" : 1,"Category" : [],"CategoryWithoutSelect" : "","selectedCategory" : "",
                                              "actualOptionDefault" : "", "showWithoutSelect" :false,"Local" :"-","Regional" : "-",
                                               "Metro": "-","ROI" : "-","NEJKKER" : "-"}];
                this.actualTemplateDataShow.push(arrayFrom);
            })
        }) 
    }
    
    addonPerServiceAddedToActualTemplateDataShow(){
       this.actualTemplateDataShow.forEach((item) =>{
                       this.mapOfServiceAndAddons.get(item.ServiceName).forEach((mapValue) =>{
                                    let copyDup = JSON.parse(JSON.stringify(this.columnShowBlank[0]));
                                    let newLocalArray = new Array();
                                    newLocalArray.push(copyDup);
                                    let arrytopush = {"Name" : mapValue,
                                                      "column": newLocalArray
                                                      }
                                    item.Services.Addon.push(arrytopush);
                                })
                           
                         
              })
     }

    connectedCallback() {
      //test date
      this.getCurrentDateTime();
         //remove below if session storage not works
        const selectedServiceDataFromStorage = sessionStorage.getItem('selectedServiceData');
        if (selectedServiceDataFromStorage) {
        this.selectedServiceDataFromLWC = JSON.parse(selectedServiceDataFromStorage);
        //console.log('Retrieved selectedServiceData from session storage');
        }
        //remove above if session storage not works
        this.mapOfServiceAndAddons = new Map();
        this.templateMethod();
        
        // total selected services added in actualTemplateDataShow
        this.selectedServiceAddedToActualTemplateDataShow();

        // addons per services added in actualTemplateDataShow
        this.addonPerServiceAddedToActualTemplateDataShow();
       
       
        const mySet = new Set();
        for (const entry of this.selectedServiceDataFromLWC.entries()) {
               const [key, value] = entry;
               mySet.add(value);
            }
        this.selectedServiceData = Array.from(mySet);
        
      this.xpressbessLogo = IMAGES + '/test.jpg';
        
    }
    closeLWC(){
       sessionStorage.clear();
      this.selectedServiceDataFromLWC =[];
      if(this.PDFSaved){
      this.showToast('Rate Card closed successfully ! ','Rate Card creation screen is closing, Please make sure you have saved the Rate Card as PDF for future need ','success');
      this[NavigationMixin.Navigate]({
            type: 'standard__recordPage',
            attributes: {
                recordId: this.recordId,
                actionName: 'view'
            }
        });
       }
       else{
         this.PDFSaved = true;
         this.showToast('Please save you rate card as PDF before closing','Click again if you want to close','Warning');
        }
      }

    generatePDF() {
      document.title= this.recordId+this.templateId;
      this.styleInputElements();
      if(this.dynamicdiscountPercentage > this.finaldiscountPercentage){
        this.finaldiscountPercentage = this.dynamicdiscountPercentage
      }
      updateOpp({ recordId: this.recordId, customRateDiscount:this.finaldiscountPercentage, isCustomRateCard: this.isCustomRateCard })
            .then(result => {
              if(result =='SUCCESS'){
               this.showToast('Updated Successfully ! ','Change in Rate Card','success');
              }
            })
            .catch(error => {
               this.showToast('Failed to Update ! ','Change in Rate Card','error');
            });

      window.print();
      this.PDFSaved = true;     
      window.addEventListener("afterprint", (event) => {
      if(this.PDFSaved){
      this.showToast('PDF saved successfully ! ','Now you can close the Rate Card ','success');}
      });
             
    }  

    conditionCheckOnChange(event){
      let currServiceName = event.target.dataset.getid;
      let currAddonName = event.target.name;
      let currSelectValue = event.target.value;

      if(currSelectValue == 'Sum of' || currSelectValue == 'Max of'){
      this.actualTemplateDataShow.forEach((item) =>{
          if(currServiceName.includes(item.ServiceName)){
          this.getFreshRateDataCustom(item.ServiceName);
           item.Services.Addon.forEach((additem) =>{
              if(additem.Name == currAddonName){
                   if(additem.column.length < 2){ 
                       let copyDup = JSON.parse(JSON.stringify(this.columnShowBlank[0]));
                       let temparray = new Array();
                       temparray.push(copyDup);
                       temparray[0].Condition = 'Condition '+ String((additem.column.length) + 1);
                       additem.column.push(temparray[0]) ;
                       this.getFreshRateDataCustom(item.ServiceName);
                     }
              }
          })
        }
      })
     }
     else{
        this.actualTemplateDataShow.forEach((item) =>{
         if(currServiceName.includes(item.ServiceName)){
           item.Services.Addon.forEach((additem) =>{
              if(additem.Name == currAddonName){
                  let localArry = new Array();
                  localArry.push(this.columnShowBlank[0]);
                  additem.column=localArry;
                  this.getFreshRateDataCustom(item.ServiceName);
                  }
          })
        }
      })
     }
     this.getConditionSlabForDefault();
    }
    
    // flat condition change handler
    flatConditionChange(event){
      let currServiceName = event.target.dataset.getid;
      let currAddonName = event.target.name;
      let currSelectValue = event.target.value;
      let currAddonCondition = event.target.dataset.key;

      if(currSelectValue == 'Slab-Flat' || currSelectValue == 'Slab-Percentage'){
       this.actualTemplateDataShow.forEach((item) =>{
        if(currServiceName.includes(item.ServiceName)){
          this.getFreshRateDataCustom(item.ServiceName);
          item.Services.Addon.forEach((additem) =>{
              if(additem.Name == currAddonName){
                      for (let i = 0; i < additem.column.length; i++) {
                      if(additem.column[i].Condition == currAddonCondition ){
                      let localVaribleColumnShow = JSON.parse(JSON.stringify(this.columnShow[0]));
                      let localArr = new Array();
                      localArr.push(localVaribleColumnShow);
                      localArr[0].Condition = String(currAddonCondition);
                      additem.column.splice(i,1, localArr[0]);
                      this.getFreshRateDataCustom(item.ServiceName);
                          }
                      }
                 }
          })
        }
      })
     }
     else{
      this.actualTemplateDataShow.forEach((item) =>{
          if(currServiceName.includes(item.ServiceName)){
           item.Services.Addon.forEach((additem) =>{
              if(additem.Name == currAddonName){
                      for (let i = 0; i < additem.column.length; i++) {
                         if(additem.column[i].Condition == currAddonCondition ){
                             let localVaribleColumnShowBlank = JSON.parse(JSON.stringify(this.columnShowBlank[0]));
                             let localArray = new Array();
                             localArray.push(localVaribleColumnShowBlank);
                             localArray[0].Condition = String(currAddonCondition);
                             additem.column.splice(i,1,localArray[0]);
                             this.getFreshRateDataCustom(item.ServiceName);
                            }
                      }   
              }
          })
        }
      })
     // empty the pushed value
      this.actualTemplateDataShow.forEach((item) =>{
          if(currServiceName.includes(item.ServiceName)){
           item.Services.Addon.forEach((additem) =>{
              if(additem.Name == currAddonName){
                this.facorBaseData.forEach((currFactItem)=>{
                      if(currAddonName.includes(currFactItem.Name)){
                        if(currSelectValue.includes(currFactItem.Slab)){
                          additem.column.forEach((currItemCol)=>{
                            if(currAddonCondition.includes(currItemCol.Condition)){
                            currItemCol.conditionRow.forEach((currSlabRow)=>{
                                   currSlabRow.FactorBase = [];
                            })
                           }
                          })
                        }
                      }
                    })  
              }
          })
        }
      })
      // pushed the Value to Factor Base 
      this.actualTemplateDataShow.forEach((item) =>{
          if(currServiceName.includes(item.ServiceName)){
           item.Services.Addon.forEach((additem) =>{
              if(additem.Name == currAddonName){
                this.facorBaseData.forEach((currFactItem)=>{
                      if(currAddonName.includes(currFactItem.Name)){
                        if(currSelectValue.includes(currFactItem.Slab)){
                          additem.column.forEach((currItemCol)=>{
                            if(currAddonCondition.includes(currItemCol.Condition)){
                            currItemCol.conditionRow.forEach((currSlabRow)=>{
                              if(!(currSlabRow.FactorBase.includes(currFactItem.FactorBase))){
                                   currSlabRow.FactorBase.push(currFactItem.FactorBase);
                              }
                            })
                           }
                          })
                        }
                      }
                    })  
              }
          })
        }
      })
     }
     this.getConditionSlabForDefault();
     this.getSlabTypeOnCondition();
     
    }
   
    conditionSelectionFlatClicked(event){
      let currServiceName = event.target.dataset.getid;
      let currAddonName = event.target.name;
      let currSelectValue = event.target.value;
      let currAddonCondition = event.target.dataset.key;

     // empty the pushed value
     
      if(currSelectValue == 'Flat' || currSelectValue == 'Percentage Base'){
      this.actualTemplateDataShow.forEach((item) =>{
          if(currServiceName.includes(item.ServiceName)){
           item.Services.Addon.forEach((additem) =>{
              if(additem.Name == currAddonName){
                this.facorBaseData.forEach((currFactItem)=>{
                      if(currAddonName.includes(currFactItem.Name)){
                        if(currSelectValue.includes(currFactItem.Slab)){
                          additem.column.forEach((currItemCol)=>{
                            if(currAddonCondition.includes(currItemCol.Condition)){
                            currItemCol.conditionRow.forEach((currSlabRow)=>{
                                   currSlabRow.FactorBase = [];
                            })
                            }
                          })
                        }
                      }
                    })  
              }
          })
        }
      })
      // pushed the Value to Factor Base 
      this.actualTemplateDataShow.forEach((item) =>{
          if(currServiceName.includes(item.ServiceName)){
           item.Services.Addon.forEach((additem) =>{
              if(additem.Name == currAddonName){
                this.facorBaseData.forEach((currFactItem)=>{
                      if(currAddonName.includes(currFactItem.Name)){
                        if(currSelectValue.includes(currFactItem.Slab)){
                          additem.column.forEach((currItemCol)=>{
                            if(currAddonCondition.includes(currItemCol.Condition)){
                            currItemCol.conditionRow.forEach((currSlabRow)=>{
                              if(!(currSlabRow.FactorBase.includes(currFactItem.FactorBase))){
                                   currSlabRow.FactorBase.push(currFactItem.FactorBase);
                              }
                             })
                            }
                          })
                        }
                      }
                    })  
              }
          })
        }
      })
     
     this.getConditionSlabForDefault();
     this.getSlabTypeOnCondition();
     
      }
    }
    handleClickAddCondition(event){
    let currService = event.target.dataset.service;
    let currAddon = event.target.dataset.addon;

    this.actualTemplateDataShow.forEach((item) =>{
          if(currService.includes(item.ServiceName)){
           item.Services.Addon.forEach((additem) =>{
              if(additem.Name == currAddon){
                   if(additem.column.length <= 4){ 
                       let copyDup = JSON.parse(JSON.stringify(this.columnShowBlank[0]));
                       let temparray = new Array();
                       temparray.push(copyDup);
                       temparray[0].Condition = 'Condition '+ String((additem.column.length) + 1);
                       additem.column.push(temparray[0]) ;
                       this.getFreshRateDataCustom(item.ServiceName);
                     }
                     else if(additem.column.length >= 5){
                       alert('Cannot add more than 5 Condition');
                     }
              }
          })
        }
      })
      this.getConditionSlabForDefault();
      this.getSlabTypeOnCondition();
    }
    
    handleClickRemoveCondition(event){
    let currService = event.target.dataset.service;
    let currAddon = event.target.dataset.addon;

    this.actualTemplateDataShow.forEach((item) =>{
          if(currService.includes(item.ServiceName)){
           item.Services.Addon.forEach((additem) =>{
              if(additem.Name == currAddon){
                   if(additem.column.length >= 2){ 
                       additem.column.pop() ;
                     }
                     else if(additem.column.length <= 1){
                       alert('Cannot remove Condition less than 1 Condition');
                     }
              }
          })
        }
      })
     }

     handleChangeRangeFrom(event){
      let currService = event.target.dataset.getid;
      let currValue = event.target.value;
      this.actualTemplateDataShow.forEach((currentItem)=>{
         if(currService.includes(currentItem.ServiceName)){
           let currFrom = currentItem.weightGroupRangeFrom;
           let currTo = currentItem.weightGroupRangeTo;
           if(currValue > currTo || currValue < currFrom){
             let errmessage='Please enter range between selected weight group'+currFrom+'to'+currTo+' '+currentItem.unit+'for'+currentItem.ServiceName;
             this.showToast('Not Valid Input! ',errmessage,'error');
           }
         }
      })

     }

     handleChangeRangeTo(event){
      let currService = event.target.dataset.getid;
      let currValue = event.target.value;
      this.actualTemplateDataShow.forEach((currentItem)=>{
         if(currService.includes(currentItem.ServiceName)){
           let currFrom = currentItem.weightGroupRangeFrom;
           let currTo = currentItem.weightGroupRangeTo;
           if(currValue > currTo || currValue < currFrom){
             let errmessage='Please enter range between selected weight group'+currFrom+'to'+currTo+' '+currentItem.unit+'for'+currentItem.ServiceName;
             this.showToast('Not Valid Input! ',errmessage,'error');
           }
         }
      })

     }

     handleClickAddRow(event){
      let currService = event.target.dataset.service;
      let currAddon = event.target.dataset.addon;
      let currCondition = event.target.dataset.condition;

       this.actualTemplateDataShow.forEach((item) =>{
          if(currService.includes(item.ServiceName)){
           item.Services.Addon.forEach((additem) =>{
              if(additem.Name == currAddon){
                additem.column.forEach((columnItem)=>{
                if(columnItem.Condition == currCondition ){
                   if(columnItem.conditionRow.length <= 9){ 
                       let copyDup = JSON.parse(JSON.stringify(this.columnShow[0].conditionRow[0]));
                       let temparray = new Array();
                       temparray.push(copyDup);
                       temparray[0].slabNumber = String((columnItem.conditionRow.length) + 1);
                       columnItem.conditionRow.push(temparray[0]) ;
                       this.getFreshRateDataCustom(item.ServiceName);
                     }
                     else if(columnItem.conditionRow.length >= 10){
                       alert('Cannot add more than 10 row');
                     }
                }

                })
              }
          })
        }
      })
      this.getSlabTypeOnCondition();
     }

     handleClickRemoveRow(event){
      let currService = event.target.dataset.service;
      let currAddon = event.target.dataset.addon;
      let currCondition = event.target.dataset.condition;

       this.actualTemplateDataShow.forEach((item) =>{
          if(currService.includes(item.ServiceName)){
           item.Services.Addon.forEach((additem) =>{
              if(additem.Name == currAddon){
                additem.column.forEach((columnItem)=>{
                  
                if(columnItem.Condition == currCondition ){
                   if(columnItem.conditionRow.length >= 2){ 
                       columnItem.conditionRow.pop() ;
                     }
                     else if(columnItem.conditionRow.length <= 1){
                       alert('Cannot remove more row than 1');
                      }
                  }

                })
              }
          })
        }
      })
     }

     SlabTypeOnChange(event){
      let currValue = event.target.value;
      let currService = event.target.dataset.servicename;
      let currAddon = event.target.dataset.addon;
      let currCondition = event.target.dataset.condition;
      let currSlabNumber = event.target.dataset.slabnumber;
      
      // Make empty Factor base before setting factor base onchange

      this.actualTemplateDataShow.forEach((curItemService)=>{
        if(currService.includes(curItemService.ServiceName)){
          curItemService.Services.Addon.forEach((curItemAddon) =>{
            if(currAddon.includes(curItemAddon.Name)){
              curItemAddon.column.forEach((columnItem)=>{
                if(currCondition.includes(columnItem.Condition)){
                  columnItem.conditionRow.forEach((currConditionRow)=>{
                    if(currSlabNumber.includes(currConditionRow.slabNumber)){
                       this.facorBaseData.forEach((currFacotrItem)=>{
                         if(currAddon.includes(currFacotrItem.Name) && currValue.includes(currFacotrItem.SlabType)){
                                currConditionRow.FactorBase=[];
                         }
                         if(currAddon.includes(currFacotrItem.Name) && currValue.includes(currFacotrItem.SlabType)){
                                currConditionRow.RangeUnit=[];
                         }
                       })
                    }
                  })
                }
              })
            }
          })
        }
      })

      this.actualTemplateDataShow.forEach((curItemService)=>{
        if(currService.includes(curItemService.ServiceName)){
          curItemService.Services.Addon.forEach((curItemAddon) =>{
            if(currAddon.includes(curItemAddon.Name)){
              curItemAddon.column.forEach((columnItem)=>{
                if(currCondition.includes(columnItem.Condition)){
                  columnItem.conditionRow.forEach((currConditionRow)=>{
                    if(currSlabNumber.includes(currConditionRow.slabNumber)){
                       this.facorBaseData.forEach((currFacotrItem)=>{
                         if(currAddon.includes(currFacotrItem.Name) && currValue.includes(currFacotrItem.SlabType) 
                         && !(currConditionRow.FactorBase.includes(currFacotrItem.FactorBase))){
                                currConditionRow.FactorBase.push(currFacotrItem.FactorBase);
                         }
                         if(typeof currFacotrItem.RangeUnit != "undefined"){
                         const split_RangeUnit = currFacotrItem.RangeUnit.split(";");
                         if(currAddon.includes(currFacotrItem.Name) && currValue.includes(currFacotrItem.SlabType) 
                         && !(currConditionRow.RangeUnit.includes(split_RangeUnit[0]))){
                                currConditionRow.RangeUnit = split_RangeUnit;
                                if(currValue.includes('Volume')){
                                  currConditionRow.validateRangeInput = false;
                                }
                                else{
                                  currConditionRow.validateRangeInput = true;
                                }
                         }
                         }
                       })
                    }
                  })
                }
              })
            }
          })
        }
      })
     }

     SlabTypeOnClick(event){
      let currValue = event.target.value;
      let currService = event.target.dataset.servicename;
      let currAddon = event.target.dataset.addon;
      let currCondition = event.target.dataset.condition;
      let currSlabNumber = event.target.dataset.slabnumber;

     // Make empty Factor base when only one Slab Type Available

      this.actualTemplateDataShow.forEach((curItemService)=>{
        if(currService.includes(curItemService.ServiceName)){
          curItemService.Services.Addon.forEach((curItemAddon) =>{
            if(currAddon.includes(curItemAddon.Name)){
              curItemAddon.column.forEach((columnItem)=>{
                if(currCondition.includes(columnItem.Condition)){
                  columnItem.conditionRow.forEach((currConditionRow)=>{
                    if(currSlabNumber.includes(currConditionRow.slabNumber)){
                       this.facorBaseData.forEach((currFacotrItem)=>{
                         if(currAddon.includes(currFacotrItem.Name) && currValue.includes(currFacotrItem.SlabType)){
                                currConditionRow.FactorBase=[];
                         }
                       })
                    }
                  })
                }
              })
            }
          })
        }
      })

      this.actualTemplateDataShow.forEach((curItemService)=>{
        if(currService.includes(curItemService.ServiceName)){
          curItemService.Services.Addon.forEach((curItemAddon) =>{
            if(currAddon.includes(curItemAddon.Name)){
              curItemAddon.column.forEach((columnItem)=>{
                if(currCondition.includes(columnItem.Condition)){
                  columnItem.conditionRow.forEach((currConditionRow)=>{
                    if(currSlabNumber.includes(currConditionRow.slabNumber)){
                       this.facorBaseData.forEach((currFacotrItem)=>{
                         if(currAddon.includes(currFacotrItem.Name) && currValue.includes(currFacotrItem.SlabType) 
                         && !(currConditionRow.FactorBase.includes(currFacotrItem.FactorBase))){
                                currConditionRow.FactorBase.push(currFacotrItem.FactorBase);
                         }
                       })
                    }
                  })
                }
              })
            }
          })
        }
      })

     }

    // dynamically fetched the value in select of default rate card template
     categorySelectOnClick(event){
      let currService = event.target.dataset.servicename;
      let currOption = event.target.dataset.option;
      let maxDef =0;
      let firstTimeSelection = true;
      this.actualTemplateDataShow.forEach((curItemService)=>{
        if(currService.includes(curItemService.ServiceName)){
          if(!(curItemService.selectedZones.length > 0)){
               this.showToast('No Zones Selected ! ','Please select atleast one zone','error'); }
         if(curItemService.selectedZones.length > 0){
          curItemService.selecteddefaultTemplateData.forEach((currFetchedData) =>{
           curItemService.actualDefaultDataShow.forEach((curractualShowFetchedData) =>{
               if(currFetchedData.Type.includes('Mandatory') && currFetchedData.IsCategorySelected != true){
                  if( !(curractualShowFetchedData.Category.includes(currFetchedData.Category))){
                                curractualShowFetchedData.Category.push(currFetchedData.Category);
                                maxDef=maxDef+1;
                         }
               }
               if(currFetchedData.IsCategorySelected == true){
                 firstTimeSelection=false;
               }
           })
          })
          if(firstTimeSelection){curItemService.maxDefaultCategory=maxDef;}       
          } 
        }
      })
     }
     
    // fetched the selected regional price value t of default rate card template
     categorySelectOnChange(event){
      let currValue = event.target.value;
      let currId = event.target.dataset.getid;
      let currService = event.target.dataset.servicename;
      let bottnOption = event.target.dataset.option;
      let currOption ='';
      this.template.querySelector(`[data-option="${bottnOption}"]`).setAttribute('disabled', true)

      this.actualTemplateDataShow.forEach((curItemService)=>{
        if(currService.includes(curItemService.ServiceName)){
          curItemService.selecteddefaultTemplateData.forEach((currFetchedData) =>{
            
             if(currFetchedData.Category.includes(currValue)){
              currFetchedData.IsCategorySelected = true;

              curItemService.actualDefaultDataShow.forEach((currShowFetchedData) =>{
                if(bottnOption.includes(currShowFetchedData.Option) && currShowFetchedData.selectedCategory == ""){
                currShowFetchedData.selectedCategory=currValue;}
              })
              
              currOption = currFetchedData.Condition;
              curItemService.actualDefaultDataShow.forEach((curractualShowFetchedData) =>{
               if(curractualShowFetchedData.selectedCategory.includes(currValue) && curractualShowFetchedData.showWithoutSelect != true){

               curractualShowFetchedData.actualOptionDefault = currFetchedData.Condition;
               curractualShowFetchedData.Local=currFetchedData.Local;
               curractualShowFetchedData.Regional=currFetchedData.Regional;
               curractualShowFetchedData.Metro=currFetchedData.Metro;
               curractualShowFetchedData.ROI=currFetchedData.ROI;
               curractualShowFetchedData.NEJKKER=currFetchedData.NEJKKER;
               
               }
            })
           }
          })
        }
      })
      // push the related default category on selecting the Category
        this.actualTemplateDataShow.forEach((curItemService)=>{
           if(currService.includes(curItemService.ServiceName)){
              curItemService.selecteddefaultTemplateData.forEach((currFetchedData) =>{
              if(currFetchedData.Condition.includes(currOption) && currFetchedData.Type.includes('Optional')){
              let currArry = JSON.parse(JSON.stringify(this.defaultSelectOptionDefination[0]));
               currArry.Option = '';
               currArry.CategoryWithoutSelect = currFetchedData.Category;
               currArry.actualOptionDefault = currFetchedData.Condition;
               currArry.Local=currFetchedData.Local;
               currArry.Regional=currFetchedData.Regional;
               currArry.Metro=currFetchedData.Metro;
               currArry.ROI=currFetchedData.ROI;
               currArry.NEJKKER=currFetchedData.NEJKKER;
               currArry.showWithoutSelect=true;
               curItemService.actualDefaultDataShow.push(currArry);
               
               curItemService.showDefaultOptionAddBotton = true;
              if(curItemService.actualDefaultDataShow.length > 2){
                 curItemService.showDefaultOptionRemoveBotton = true;}        
              
              if(curItemService.actualDefaultDataShow.length >= (curItemService.maxDefaultCategory)*2){
                 curItemService.showDefaultOptionAddBotton = false;}        
              }
            })
            }
          })

    }

    handleClickAddOption(event){
      let currService = event.target.dataset.servicename;
      
      this.actualTemplateDataShow.forEach((curItemService)=>{
           if(curItemService.ServiceName.includes(currService)){
               let currArry = JSON.parse(JSON.stringify(this.defaultSelectOptionDefination[0]));
               currArry.Option = currArry.Option+(curItemService.actualDefaultDataShow.length/2);
               currArry.Local="-";
               currArry.Regional="-";
               currArry.Metro="-";
               currArry.ROI="-";
               currArry.NEJKKER="-";
               if(curItemService.actualDefaultDataShow.length < (curItemService.maxDefaultCategory)*2){
               curItemService.actualDefaultDataShow.push(currArry);} 
              curItemService.showDefaultOptionAddBotton = false;
              curItemService.showDefaultOptionRemoveBotton = false;
             }
            
          })
       
    }

    handleClickRemoveOption(event){
      let currService = event.target.dataset.servicename;
      
      this.actualTemplateDataShow.forEach((curItemService)=>{
           if(curItemService.ServiceName.includes(currService)){
              if(curItemService.actualDefaultDataShow.length > 2){
               const popElem = curItemService.actualDefaultDataShow.pop();
               const popElem1 = curItemService.actualDefaultDataShow.pop();
               curItemService.selecteddefaultTemplateData.forEach((currFetchedData) =>{
                 if((currFetchedData.Category.includes(popElem.selectedCategory) && currFetchedData.Condition.includes(popElem.actualOptionDefault))
                || ((currFetchedData.Category.includes(popElem1.selectedCategory) && currFetchedData.Condition.includes(popElem1.actualOptionDefault)))){
                  currFetchedData.IsCategorySelected = false;}
               })
              } 
              curItemService.showDefaultOptionAddBotton = true;
              if(curItemService.actualDefaultDataShow.length > 2){
              curItemService.showDefaultOptionRemoveBotton = true;     
              }
              else{curItemService.showDefaultOptionRemoveBotton = false; }
           }
          })
    }
    handleClickResetOption(event){
     let currService = event.target.dataset.servicename;
      
      this.actualTemplateDataShow.forEach((curItemService)=>{
           if(curItemService.ServiceName.includes(currService)){
              let currArry = JSON.parse(JSON.stringify(this.defaultSelectOptionDefination[0]));
              curItemService.actualDefaultDataShow = [];
              curItemService.actualDefaultDataShow.push(currArry);
              curItemService.showDefaultOptionAddBotton = false;
              curItemService.showDefaultOptionRemoveBotton = false; 
              this.template.querySelector("select[data-option]").removeAttribute('disabled');

              curItemService.selecteddefaultTemplateData.forEach((currFetchedData) =>{
              currFetchedData.IsCategorySelected = false;
              })     
           }
            
          }) 
    }

    onInputDiscountChangeHandler(event){
      let changeVal = event.target.textContent;
      let currVal = event.target.dataset.value;
      let currLabel = event.target.dataset.label;
      let currId = event.target.id;
      let changeRateInPercentage = 0;
      
      if(!(isNaN(changeVal))){
       changeRateInPercentage= Math.abs(((currVal-changeVal)/currVal)*100);
       if( changeRateInPercentage > 100){
         this.showToast('More than 100% change in Rate!','Rate modified more than 100%','warning');
              this.template.querySelectorAll("td[data-value]").forEach((currItem)=>{
                if(currItem.getAttribute("id") == currId && currItem.getAttribute("data-label") == currLabel ){
                  currItem.setAttribute("style","background-color: red; color: black;text-align:center;");}
              })
              
       }
       else if( changeRateInPercentage < 100 && changeRateInPercentage >= 50){
              this.template.querySelectorAll("td[data-value]").forEach((currItem)=>{
                if(currItem.getAttribute("id") == currId && currItem.getAttribute("data-label") == currLabel ){
                  currItem.setAttribute("style","background-color: orange; color: black;text-align:center;");}
              })
              
       }
       else if( changeRateInPercentage < 50 && changeRateInPercentage >= 25){
              this.template.querySelectorAll("td[data-value]").forEach((currItem)=>{
                if(currItem.getAttribute("id") == currId && currItem.getAttribute("data-label") == currLabel ){
                  currItem.setAttribute("style","background-color: yellow; color: black;text-align:center;");}
              })
              
       }
       else if( changeRateInPercentage < 25 && changeRateInPercentage > 0){
              this.template.querySelectorAll("td[data-value]").forEach((currItem)=>{
                if(currItem.getAttribute("id") == currId && currItem.getAttribute("data-label") == currLabel ){
                  currItem.setAttribute("style","background-color: #90EE90; color: black;text-align:center;");}
              })
              
       }
       this.dynamicdiscountPercentage = changeRateInPercentage;
      }
     else{
         this.showToast('Not a Number !','Please enter correct input in Number formate only','error');
         event.target.textContent=currVal;
      }
    }
     addBox() {
        if (!this.showFirstInput) {
            this.showFirstInput = true;
        } 
        else if (!this.showSecondInput) {
            this.showSecondInput = true;
        } else if (!this.showThirdInput) {
            this.showThirdInput = true;
        } else if (!this.showFourthInput) {
            this.showFourthInput = true;
        }
        else if (!this.showFifthInput) {
            this.showFifthInput = true;
        }
        else if (!this.showSixthInput) {
            this.showSixthInput = true;
        }
        else if (!this.showSeventhInput) {
            this.showSeventhInput = true;
        }
    }

    removeBox() {
        if(this.showSeventhInput){
          this.showSeventhInput = false;
        }else if(this.showSixthInput){
          this.showSixthInput = false;
        }else if( this.showFifthInput){
           this.showFifthInput= false;
        }else if (this.showFourthInput) {
            this.showFourthInput = false;
        } else if (this.showThirdInput) {
            this.showThirdInput = false;
        } else if (this.showSecondInput) {
            this.showSecondInput = false;
        } else if (this.showFirstInput) {
            this.showFirstInput = false;
        }
    }

    reset() {
        this.showFirstInput = false;
        this.showSecondInput = false;
        this.showThirdInput = false;
        this.showFourthInput = false;
        this.showFifthInput= false;
        this.showSixthInput = false;
        this.showSeventhInput = false;
    }
    styleInputElements() {
    this.template.querySelectorAll(`[data-id="notvisibleafterprint"]`).forEach((currentItem) => {
        currentItem.setAttribute("style","border: none;");
         });
   }
    styleTermCond(event) {
    this.template.querySelectorAll(`[data-id="notvisibleafterprintTerm"]`).forEach((currentItem) => {
        currentItem.setAttribute("style","border: none;");
         });
   }

   
    showToast(title, message, variant) {
        const evt = new ShowToastEvent({
            title: title,
            message: message,
            variant: variant,
        });
        this.dispatchEvent(evt);
    }
}