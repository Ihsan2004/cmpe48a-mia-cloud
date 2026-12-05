apiVersion: apps/v1
kind: Deployment
metadata:
  name: mia-search
  namespace: mia
  labels:
    app: mia-search
spec:
  replicas: 1
  selector:
    matchLabels:
      app: mia-search
  template:
    metadata:
      labels:
        app: mia-search
    spec:
      containers:
        - name: mia-search
          image: __ARTIFACT_REGISTRY_URL__/mia-search:__IMAGE_TAG__
          imagePullPolicy: Always
          ports:
            - containerPort: 8000
          env:
            - name: PORT
              value: "8000"
          envFrom:
            - secretRef:
                name: mia-secrets
          resources:
            requests:
              cpu: 100m
              memory: 256Mi
            limits:
              cpu: 400m
              memory: 512Mi
          readinessProbe:
            httpGet:
              path: /health
              port: 8000
            initialDelaySeconds: 5
            periodSeconds: 10
          livenessProbe:
            httpGet:
              path: /health
              port: 8000
            initialDelaySeconds: 15
            periodSeconds: 20
---
apiVersion: v1
kind: Service
metadata:
  name: mia-search
  namespace: mia
  labels:
    app: mia-search
spec:
  type: ClusterIP
  selector:
    app: mia-search
  ports:
    - name: http
      port: 8000
      targetPort: 8000
---
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: mia-search-hpa
  namespace: mia
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: mia-search
  minReplicas: 1
  maxReplicas: 4
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 50
