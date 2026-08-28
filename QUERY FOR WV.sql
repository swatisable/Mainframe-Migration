  SELECT *
  FROM   ARTCASE A                                    
      ,ARTINDV I                                    
  WHERE (A.CONTEXT_CD     = 'CTSCASWV'  OR      
       A.CONTEXT_CD     = 'CTSESTWV' OR      
       A.CONTEXT_CD     = 'CTSCASCH-WV')        
  AND  A.CLIENT_CD      = '645'           
  AND  A.INDV_ID        = I.INDV_ID                 
  AND  I.CLIENT_CD      = '645'           
  AND  A.CLIENT_CD      = I.CLIENT_CD               
  AND  A.CASE_STATUS_CD = 'OPEN'                    
  AND SUBSTR(A.CASE_STATUS_CD,1,4) = 'OPEN' ;;;;;        
  AND  A.CASE_OPEN_DT   = CURRENT-DATE          
  AND  A.DOS_FROM_DT   >= CURRENT-DATE            