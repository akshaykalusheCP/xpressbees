import { LightningElement,track,api,wire } from 'lwc';
import modal from "@salesforce/resourceUrl/customModalForLWCLength";
import { loadStyle } from "lightning/platformResourceLoader";
import { CloseActionScreenEvent } from 'lightning/actions';
import { NavigationMixin } from 'lightning/navigation';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import getServiceType from '@salesforce/apex/CreatePricingMatrixHelper.getServiceType';
import getAddonType from '@salesforce/apex/CreatePricingMatrixHelper.getAddonType';
import getMandatoryAddons from '@salesforce/apex/CreatePricingMatrixHelper.getMandatoryAddons';
export default class CreatePricingMatrix extends NavigationMixin(LightningElement) {
@api recordId;
@api templateforwhom ='Client';
@api selectedValuesServiceType = [];
@api selectedServiceName = '';
@api selectedServiceData = [];
@api selectedValuesAddons = [];
@api selectedValueSurcharges = [];
@track optionLstSet = new Set();
@track serviceDisplayLst = [];
@track addonOptionLst = [];
@track optionZoneSlab = [];
@api  selectedDatatoLWC = [];
addonBottonId;
surgechargeBotonId;
discountChecked;
weightGroupSelected = false;
showAddonSelection =false;
showSurchargeSelection =false;

@track weightGroupArr = [
                         {label : 'Normal (0 -5 KG)', value : 'Normal (0 -5 KG)', rangefrom : 0,rangeto : 5 ,unit :'Kg'},
                         {label : 'Heavies (5 -15 Kg)', value : 'Heavies (5 -15 Kg)', rangefrom : 5,rangeto : 15 ,unit :'Kg'},
                         {label : 'Ultra Heavies (15 - 100 Kg)', value : 'Ultra Heavies (15 - 100 Kg)', rangefrom : 15,rangeto : 100 ,unit :'Kg'}
                         ]
@wire(getServiceType,{recordId : '$recordId'}) getServiceTypeList({ data,error }){
            if (data) {
             this.optionMapVal = [];
             this.optionLstSet.clear();
             this.serviceDisplayLst = Object.keys(data).map(item=>({ "label": data[item].Name,
                                                                     "ServiceName" : data[item].Name,
                                                                     "value": data[item].Service_Code__c,
                                                                     "ServiceCode" : data[item].Service_Code__c,
                                                                     "DomInt" : data[item].Dom_Int__c,
                                                                     "Vertical" : data[item].Vertical__c,
                                                                     "MOT" : data[item].MOT__c,
                                                                     "Direction" : data[item].Direction__c,
                                                                     "TATCatagory" : data[item].TAT_Category__c,
                                                                     "Addons" : " ",
                                                                     "Surcharge" : " ",
                                                                     "Discount" : " ",
                                                                     "weightGroup" : " ",
                                                                     "weightGroupRangeFrom" : " ",
                                                                     "weightGroupRangeTo" : " ",
                                                                     "unit" : " ",
                                                                     "objectRecordId" : this.recordId}),)
            
        } 
      else if (error) {
            console.log("Error in fetching the service types");       }
    }
    connectedCallback() {
    Promise.all([loadStyle(this, modal)])
     }
    get templateforwhomoptions() {
        return [
            { label: 'Client', value: 'Client' },
            { label: 'Partner', value: 'Partner' }
              ];
    }
    get weightGroupOptions(){
        return this.weightGroupArr;
    }
    handleChangeTemplateSelection(event) {
        this.templateforwhom = event.detail.value;
        
    }
    handleChangeWeightGroupOptions(event) {
       let valueForWeightGroup = event.detail.value;
       if(valueForWeightGroup.length > 0){
       this.weightGroupSelected = true;}
       let currServiceName = event.target.dataset.name;
       this.selectedServiceData.forEach((currItem)=>{
           if(currServiceName == currItem.ServiceName){
               currItem.weightGroup = valueForWeightGroup;
               let localRangeFrom =0;
               let localRangeTo =0;
               let firstTime = false;
               let localUnit ='';
               this.weightGroupArr.forEach((curIt)=>{
                   if(valueForWeightGroup.includes(curIt.value) ){
                       if(localRangeFrom <= curIt.rangefrom && firstTime == true){localRangeFrom = localRangeFrom;}
                       else { localRangeFrom = curIt.rangefrom;firstTime= true;}
                       if(curIt.rangeto >= localRangeTo){localRangeTo = curIt.rangeto;}
                       localUnit=curIt.unit;
                  }
               })
               currItem.weightGroupRangeFrom = localRangeFrom;
               currItem.weightGroupRangeTo = localRangeTo;
               currItem.unit =localUnit ;
           }
       })
    }
    handleChangeServiceTypeSelection(event) {
        this.selectedValuesServiceType = event.detail.value;
        this.selectedServiceData = [];
        this.selectedServiceName = ' ';
        this.serviceDisplayLst.forEach((currentItem) => {
            if(this.selectedValuesServiceType.includes(currentItem.ServiceCode)){
                 this.selectedServiceData.push(currentItem);
                 this.selectedServiceName +=currentItem.label+',';
                 this.addonBottonId = currentItem.ServiceCode;
                 this.mandatoryAddon();
            }
        });
    }
    handleClickAddon(event){
        this.addonBottonId = event.target.dataset.name;
        getAddonType({serviceCode : this.addonBottonId}).then(result => {
             this.selectedValuesAddons = [];
             this.addonOptionLst=[];
             this.addonOptionLst = Object.keys(result).map(item=>({ "label": result[item].Name,
                                                                  "value": result[item].Name,
                                                                  "Type" : result[item].Type__c}))
            
        }).catch(error => {

            console.error('Error occur while fetching the addons List'+error);

        });
        this.showAddonSelection = true;
    }
    mandatoryAddon(){
     let mandatory;
       this.selectedServiceData.forEach((currentItem) => {
            if(this.addonBottonId == currentItem.ServiceCode){
                getMandatoryAddons({serviceCode : this.addonBottonId}).then(result => {
                mandatory = Object.keys(result).map(item =>({ "Type" : result[item].Type__c ,
                                                                  "Name" : result[item].Name ,
                                                                 "ServiceCode" : result[item].Service_Code__c}))
                
                if(mandatory.length > 0){
                let currentManItemName = '';
                mandatory.forEach((currentManItem) =>{  
                    if(currentManItem.ServiceCode == currentItem.ServiceCode ){
                    currentManItemName = currentManItemName + currentManItem.Name +',';
                    }
                })
                
                currentItem.Addons= currentManItemName  + this.selectedValuesAddons;  }
                else{
                 currentItem.Addons= ''+ this.selectedValuesAddons;  
                }
                this.selectedValuesAddons = [];
                }).catch(error => {

                console.error('Error occur while fetching the addons List'+error);

                 });
            }
        });
    }
    handleClickSelectedAddon(){
        this.mandatoryAddon();
        this.showAddonSelection = false;
    }
    handleClickSelectedAddonCancel(){
       this.showAddonSelection = false;
    }
    handleChangeAddonSelection(event) {
        this.selectedValuesAddons = event.detail.value;
        }




    handleClickSurcharge(event){
      this.surgechargeBotonId = event.target.dataset.name;
      this.selectedValueSurcharges = [];
       this.showSurchargeSelection=true;

    }
    handleClickSelectedSurgeCharge(){
            this.selectedServiceData.forEach((currentItem) => {
            if(this.surgechargeBotonId == currentItem.ServiceCode){
                currentItem.Surcharge=''+this.selectedValueSurcharges;
            }
        });
        this.showSurchargeSelection = false;

    }
    handleClickSelectedSurchargeCancel(event){
        this.showSurchargeSelection=false;
    }
    get surchargelst() {
        return [
            { label: 'Fuel Surcharge', value: 'Fuel Surcharge' },
            { label: 'Delivery Attempt', value: 'Delivery Attempt' }
              ];
    }

    handleChangeSurchargesSelection(event) {
        this.selectedValueSurcharges = event.detail.value;
        }

   handleClickOnPricingMatrix(event){
       sessionStorage.clear();
       if(this.selectedServiceData.length == 0 || this.weightGroupSelected == false ){
        if(this.selectedServiceData.length == 0){
        this.dispatchEvent(
                new ShowToastEvent({
                    title: 'No Service has selected ! ',
                    message: 'You cannot move to the next page without selecting Service type',
                    variant: 'error'
                }),
            );}
            else if(this.weightGroupSelected == false ){
            this.dispatchEvent(
                new ShowToastEvent({
                    title: 'No Weight Group has selected ! ',
                    message: 'You cannot move to the next page without selecting Weight Group',
                    variant: 'error'
                }),
            );}
       }
       else{
           //remove below if session storage not works
           sessionStorage.setItem('selectedServiceData', JSON.stringify(this.selectedServiceData));
        //remove above if session storage not works
       this[NavigationMixin.Navigate]({
            type: "standard__component",
            attributes: {
                componentName : "c__navigationHelper"
            },
            state: {
                c__selectedServiceData: this.selectedServiceData,
                c__templateforwhom : this.templateforwhom,
                c__selectedValuesServiceType : this.selectedServiceName
            }
        });
       }
   }

   handleClickOnCancelPricingMatrix(){
       this.dispatchEvent(new CloseActionScreenEvent());
   }
   
   handleClickDiscount(event){
       this.discountChecked = event.target.dataset.name;
       console.log(event.target.checked);
        this.selectedServiceData.forEach((currItem)=>{
            if(this.discountChecked == currItem.ServiceCode){
                if(event.target.checked == true ){
                   currItem.Discount = "YES";
                }
            }
        })

   }
}